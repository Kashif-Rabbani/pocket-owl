// SPDX-License-Identifier: GPL-3.0-or-later
// Stand-in for the MASShortcut framework API that the ported Rectangle code calls, so those
// call sites compile unchanged. Backed by NookCore (Shortcut, HotKeyCenter, ShortcutRecorderView).
import AppKit
import Carbon.HIToolbox
import NookCore

// MARK: - MASShortcut

/// A key code plus modifier flags. Not final: MouseButtonShortcut subclasses it.
class MASShortcut: NSObject {
    let keyCode: Int
    let modifierFlags: NSEvent.ModifierFlags

    init(keyCode: Int, modifierFlags: NSEvent.ModifierFlags) {
        let core = NookCore.Shortcut(keyCode: keyCode, modifierFlags: modifierFlags)
        self.keyCode = core.keyCode
        self.modifierFlags = core.modifierFlags
    }

    var core: NookCore.Shortcut { NookCore.Shortcut(keyCode: keyCode, modifierFlags: modifierFlags) }

    /// "⌃⌥⇧⌘" subset.
    var modifierFlagsString: String { core.modifierString }

    /// "←", "F", "F5".
    var keyCodeString: String? { core.keyString }

    /// Lowercase key for an NSMenuItem key equivalent, or nil when there is none.
    var keyCodeStringForKeyEquivalent: String? {
        switch keyCode {
        case kVK_LeftArrow: return String(Character(UnicodeScalar(NSLeftArrowFunctionKey)!))
        case kVK_RightArrow: return String(Character(UnicodeScalar(NSRightArrowFunctionKey)!))
        case kVK_UpArrow: return String(Character(UnicodeScalar(NSUpArrowFunctionKey)!))
        case kVK_DownArrow: return String(Character(UnicodeScalar(NSDownArrowFunctionKey)!))
        case kVK_Delete: return String(Character(UnicodeScalar(NSBackspaceCharacter)!))
        case kVK_ForwardDelete: return String(Character(UnicodeScalar(NSDeleteFunctionKey)!))
        case kVK_Return: return "\r"
        case kVK_Tab: return "\t"
        case kVK_Space: return " "
        case kVK_Escape: return "\u{1b}"
        default:
            let s = core.keyString
            return s.count == 1 ? s.lowercased() : nil
        }
    }

    override var description: String { modifierFlagsString + (keyCodeString ?? "") }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? MASShortcut else { return false }
        return keyCode == other.keyCode && modifierFlags == other.modifierFlags
    }

    override var hash: Int { core.hashValue }
}

// MARK: - Dictionary transformer

/// Registered on first access, so `ValueTransformer(forName:)` always finds it.
let MASDictionaryTransformerName: String = {
    let name = "MASDictionaryTransformer"
    ValueTransformer.setValueTransformer(MASDictionaryTransformer(), forName: NSValueTransformerName(name))
    return name
}()

/// `{keyCode, modifierFlags}` dict <-> MASShortcut. A nil shortcut becomes an empty dict, which
/// overrides a registered default ("no shortcut").
final class MASDictionaryTransformer: ValueTransformer {
    override class func transformedValueClass() -> AnyClass { MASShortcut.self }
    override class func allowsReverseTransformation() -> Bool { true }

    /// Untrusted defaults data in, nil for anything malformed.
    override func transformedValue(_ value: Any?) -> Any? {
        guard let core = NookCore.Shortcut(dictionary: value as? [String: Any]) else { return nil }
        return MASShortcut(keyCode: core.keyCode, modifierFlags: core.modifierFlags)
    }

    override func reverseTransformedValue(_ value: Any?) -> Any? {
        guard let shortcut = value as? MASShortcut else { return [String: Any]() }
        return shortcut.core.dictionary
    }

    static func dictionary(for shortcut: MASShortcut?) -> [String: Any] {
        shortcut?.core.dictionary ?? [:]
    }
}

// MARK: - Binder

/// Global hotkeys bound to defaults keys (MASShortcutBinder API over HotKeyCenter).
final class MASShortcutBinder: NSObject {
    private static let instance = MASShortcutBinder()
    static func shared() -> MASShortcutBinder? { instance }

    /// Kept for API shape; the transformer is always MASDictionaryTransformer.
    var bindingOptions: [NSBindingOption: Any] = [:]
    var userDefaults: UserDefaults = .standard

    func registerDefaultShortcuts(_ shortcuts: [String: MASShortcut]) {
        userDefaults.register(defaults: shortcuts.mapValues { $0.core.dictionary })
    }

    func bindShortcut(withDefaultsKey defaultsKey: String, toAction action: @escaping () -> Void) {
        let defaults = userDefaults
        MainActor.assumeIsolated {
            HotKeyCenter.shared.bind(defaultsKey: defaultsKey, defaults: defaults) { action() }
        }
    }

    func breakBinding(withDefaultsKey defaultsKey: String) {
        MainActor.assumeIsolated { HotKeyCenter.shared.unbind(defaultsKey: defaultsKey) }
    }
}

// MARK: - Validator

class MASShortcutValidator: NSObject {
    /// MASShortcut rules: function keys always; otherwise a modifier is required, and
    /// Option-only combos are allowed for Space and Escape only (others type characters).
    func isShortcutValid(_ shortcut: MASShortcut!) -> Bool {
        guard let shortcut else { return false }
        let core = shortcut.core
        if NookCore.Shortcut.functionKeys.contains(core.keyCode) { return true }
        let mods = core.modifierFlags
        if mods.isEmpty { return false }
        if mods.contains(.command) || mods.contains(.control) { return true }
        if mods.contains(.option) && (core.keyCode == kVK_Space || core.keyCode == kVK_Escape) { return true }
        return false
    }

    /// True if an enabled macOS symbolic hotkey (Mission Control, Spotlight...) uses it.
    func isShortcutAlreadyTaken(bySystem shortcut: MASShortcut!, explanation: AutoreleasingUnsafeMutablePointer<NSString?>!) -> Bool {
        guard let shortcut else { return false }
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr, let hotKeys = unmanaged?.takeRetainedValue() as? [[String: Any]] else {
            return false
        }
        let wantedMods = shortcut.core.carbonModifiers
        for hotKey in hotKeys {
            guard (hotKey[kHISymbolicHotKeyEnabled] as? Bool) == true,
                  (hotKey[kHISymbolicHotKeyCode] as? Int) == shortcut.keyCode,
                  let mods = hotKey[kHISymbolicHotKeyModifiers] as? Int,
                  UInt32(truncatingIfNeeded: mods) & UInt32(cmdKey | optionKey | controlKey | shiftKey) == wantedMods
            else { continue }
            explanation?.pointee = "This combination is used by a macOS system shortcut." as NSString
            return true
        }
        return false
    }

    /// Nook has no main menu with key equivalents worth guarding.
    func isShortcut(_ shortcut: MASShortcut!, alreadyTakenIn menu: NSMenu!, explanation: AutoreleasingUnsafeMutablePointer<NSString?>!) -> Bool {
        false
    }

    /// Combined check used by MASShortcutView.
    func accepts(_ shortcut: MASShortcut) -> Bool {
        isShortcutValid(shortcut) && !isShortcutAlreadyTaken(bySystem: shortcut, explanation: nil)
    }
}

private extension NookCore.Shortcut {
    static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]
}

// MARK: - Recorder view

/// MASShortcutView API over NookCore's recorder. Bound to a defaults key: shows its value,
/// writes recorded shortcuts there, and follows outside changes. KVO key `recording` comes
/// from ShortcutRecorderView.
class MASShortcutView: ShortcutRecorderView {
    /// ShortcutRecordingObserver posts the recording notification for these views.
    override var postsRecordingNotification: Bool { false }
    private var storedValue: MASShortcut?
    private var defaultsObserver: NSObjectProtocol?
    var userDefaults: UserDefaults = .standard

    var associatedUserDefaultsKey: String? {
        didSet { observeDefaults() }
    }

    func setAssociatedUserDefaultsKey(_ key: String?, withTransformerName transformerName: String) {
        associatedUserDefaultsKey = key
    }

    var shortcutValidator: MASShortcutValidator? {
        didSet {
            validator = shortcutValidator.map { v in
                { core in v.accepts(MASShortcut(keyCode: core.keyCode, modifierFlags: core.modifierFlags)) }
            }
        }
    }

    /// Setting it writes the bound defaults key (empty dict when nil).
    @objc dynamic var shortcutValue: MASShortcut? {
        get { storedValue }
        set {
            storedValue = newValue
            shortcut = newValue?.core
            if let key = associatedUserDefaultsKey {
                userDefaults.set(MASDictionaryTransformer.dictionary(for: newValue), forKey: key)
            }
        }
    }

    override func shortcutDidChange() {
        shortcutValue = shortcut.map { MASShortcut(keyCode: $0.keyCode, modifierFlags: $0.modifierFlags) }
    }

    override var displayText: String {
        if isRecording || storedValue == nil { return super.displayText }
        return storedValue?.description ?? super.displayText
    }

    private func observeDefaults() {
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        defaultsObserver = nil
        refreshFromDefaults()
        guard associatedUserDefaultsKey != nil else { return }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: userDefaults, queue: .main
        ) { [weak self] _ in
            self?.refreshFromDefaults()
        }
    }

    /// Reads the bound value without writing it back.
    private func refreshFromDefaults() {
        let value = associatedUserDefaultsKey.flatMap { key in
            (MASDictionaryTransformer().transformedValue(userDefaults.dictionary(forKey: key)) as? MASShortcut)
                .map(MouseButtonShortcut.displayable)
        }
        guard value != storedValue else { return }
        willChangeValue(forKey: "shortcutValue")
        storedValue = value
        shortcut = value?.core
        didChangeValue(forKey: "shortcutValue")
    }

    isolated deinit {
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
    }
}
