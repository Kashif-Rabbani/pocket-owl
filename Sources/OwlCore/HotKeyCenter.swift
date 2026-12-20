// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox

/// Global hotkeys through one Carbon event handler and `RegisterEventHotKey`.
@MainActor
public final class HotKeyCenter {
    public static let shared = HotKeyCenter()

    /// Posted with a Bool object when any shortcut recorder starts or stops recording.
    /// Same name WindowKit's recorders post, so every recorder suspends every hotkey.
    public static let recordingNotification = Notification.Name("shortcutRecording")

    /// 'POWL'
    nonisolated static let signature: OSType = 0x504F_574C

    private struct Entry {
        let carbonID: UInt32
        let ref: EventHotKeyRef
        let shortcut: Shortcut
        let handler: @MainActor () -> Void
    }

    /// While a recorder records, hotkeys are unregistered (a registered hotkey would swallow
    /// the very key being recorded) and kept here until recording ends.
    private var suspended: [String: (shortcut: Shortcut, handler: @MainActor () -> Void)]?
    private var recordingObserver: NSObjectProtocol?

    private var entries: [String: Entry] = [:]
    private var idsByCarbonID: [UInt32: String] = [:]
    private var nextCarbonID: UInt32 = 1
    private var handlerInstalled = false
    private var bindings: [String: (defaults: UserDefaults, current: Shortcut?, observer: NSObjectProtocol)] = [:]

    private init() {
        recordingObserver = NotificationCenter.default.addObserver(
            forName: Self.recordingNotification, object: nil, queue: .main
        ) { [weak self] note in
            let recording = note.object as? Bool ?? false
            MainActor.assumeIsolated { self?.setSuspended(recording) }
        }
    }

    /// Unregisters every hotkey (true) or registers them again (false).
    public func setSuspended(_ suspend: Bool) {
        if suspend {
            guard suspended == nil else { return }
            suspended = entries.mapValues { ($0.shortcut, $0.handler) }
            for entry in entries.values { UnregisterEventHotKey(entry.ref) }
            entries.removeAll()
            idsByCarbonID.removeAll()
        } else {
            guard let saved = suspended else { return }
            suspended = nil
            for (id, item) in saved { register(id: id, shortcut: item.shortcut, handler: item.handler) }
        }
    }

    public var isSuspended: Bool { suspended != nil }

    /// Registers (or replaces) the hotkey for `id`. Returns false if the system refused it.
    @discardableResult
    public func register(id: String, shortcut: Shortcut, handler: @escaping @MainActor () -> Void) -> Bool {
        unregister(id: id)
        if suspended != nil {
            suspended?[id] = (shortcut, handler)
            return true
        }
        guard installHandlerIfNeeded() else { return false }
        let carbonID = nextCarbonID
        nextCarbonID &+= 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.carbonKeyCode, shortcut.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: carbonID),
            GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        entries[id] = Entry(carbonID: carbonID, ref: ref, shortcut: shortcut, handler: handler)
        idsByCarbonID[carbonID] = id
        return true
    }

    public func unregister(id: String) {
        suspended?[id] = nil
        guard let entry = entries.removeValue(forKey: id) else { return }
        idsByCarbonID[entry.carbonID] = nil
        UnregisterEventHotKey(entry.ref)
    }

    public func isRegistered(id: String) -> Bool { entries[id] != nil }

    /// Keeps the hotkey for `defaultsKey` in sync with the `{keyCode, modifierFlags}` dict stored there.
    /// The binding id is the defaults key. A missing or invalid value unregisters it.
    public func bind(defaultsKey: String, defaults: UserDefaults = .standard, handler: @escaping @MainActor () -> Void) {
        unbind(defaultsKey: defaultsKey)
        let observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: defaults, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshBinding(defaultsKey, handler: handler) }
        }
        bindings[defaultsKey] = (defaults, nil, observer)
        apply(defaultsKey, shortcut: Shortcut(dictionary: defaults.dictionary(forKey: defaultsKey)), handler: handler)
    }

    public func unbind(defaultsKey: String) {
        guard let binding = bindings.removeValue(forKey: defaultsKey) else { return }
        NotificationCenter.default.removeObserver(binding.observer)
        unregister(id: defaultsKey)
    }

    private func refreshBinding(_ key: String, handler: @escaping @MainActor () -> Void) {
        guard let binding = bindings[key] else { return }
        let shortcut = Shortcut(dictionary: binding.defaults.dictionary(forKey: key))
        guard shortcut != binding.current else { return }
        apply(key, shortcut: shortcut, handler: handler)
    }

    private func apply(_ key: String, shortcut: Shortcut?, handler: @escaping @MainActor () -> Void) {
        bindings[key]?.current = shortcut
        if let shortcut, shortcut.isValidGlobalShortcut {
            register(id: key, shortcut: shortcut, handler: handler)
        } else {
            unregister(id: key)
        }
    }

    fileprivate func fire(carbonID: UInt32) {
        guard let id = idsByCarbonID[carbonID], let entry = entries[id] else { return }
        entry.handler()
    }

    private func installHandlerIfNeeded() -> Bool {
        if handlerInstalled { return true }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), hotKeyCallback, 1, &spec, nil, nil)
        handlerInstalled = status == noErr
        return handlerInstalled
    }
}

private func hotKeyCallback(_: EventHandlerCallRef?, _ event: EventRef?, _: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
        nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
    guard status == noErr, hotKeyID.signature == HotKeyCenter.signature else {
        return OSStatus(eventNotHandledErr)
    }
    let carbonID = hotKeyID.id
    // The application event target delivers on the main thread.
    MainActor.assumeIsolated { HotKeyCenter.shared.fire(carbonID: carbonID) }
    return noErr
}
