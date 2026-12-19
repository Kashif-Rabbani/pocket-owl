// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox

/// Global hotkeys through one Carbon event handler and `RegisterEventHotKey`.
@MainActor
public final class HotKeyCenter {
    public static let shared = HotKeyCenter()

    /// 'NOOK'
    nonisolated static let signature: OSType = 0x4E4F_4F4B

    private struct Entry {
        let carbonID: UInt32
        let ref: EventHotKeyRef
        let handler: @MainActor () -> Void
    }

    private var entries: [String: Entry] = [:]
    private var idsByCarbonID: [UInt32: String] = [:]
    private var nextCarbonID: UInt32 = 1
    private var handlerInstalled = false
    private var bindings: [String: (defaults: UserDefaults, current: Shortcut?, observer: NSObjectProtocol)] = [:]

    private init() {}

    /// Registers (or replaces) the hotkey for `id`. Returns false if the system refused it.
    @discardableResult
    public func register(id: String, shortcut: Shortcut, handler: @escaping @MainActor () -> Void) -> Bool {
        unregister(id: id)
        guard installHandlerIfNeeded() else { return false }
        let carbonID = nextCarbonID
        nextCarbonID &+= 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.carbonKeyCode, shortcut.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: carbonID),
            GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        entries[id] = Entry(carbonID: carbonID, ref: ref, handler: handler)
        idsByCarbonID[carbonID] = id
        return true
    }

    public func unregister(id: String) {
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
