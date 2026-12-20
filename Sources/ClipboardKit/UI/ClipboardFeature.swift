// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import OwlCore
import SwiftUI

/// F6 facade: owns the store, monitor, panel and hotkeys.
@MainActor
public final class ClipboardFeature {
    public static let shared = ClipboardFeature()

    private let settings = ClipboardSettings()
    private(set) var store: ClipboardStore?
    private var monitor: ClipboardMonitor?
    private var panel: ClipboardPanelController?
    private var sequence: PasteSequence?
    private var startError: String?
    private let log = Log.make("clipboard")

    /// Opens the app's Settings on the Clipboard pane. Set by the app.
    public var openSettings: () -> Void = {}

    private init() {}

    public func start() {
        guard store == nil else { return }
        settings.seedHotkeyDefaults()
        let store: ClipboardStore
        do {
            let dir = try PrivateFiles.appSupportDir().appendingPathComponent("Clipboard", isDirectory: true)
            store = try ClipboardStore(directory: dir, secure: SecureStore(provider: KeychainKeyProvider()), settings: settings)
        } catch {
            // No plaintext fallback: without the key, history is off.
            startError = "Clipboard history is off: its encryption key is unavailable."
            log.error("clipboard store unavailable: \(String(describing: error), privacy: .private)")
            return
        }
        self.store = store
        Paster.store = store
        Paster.settings = settings
        let monitor = ClipboardMonitor(store: store, settings: settings)
        monitor.start()
        self.monitor = monitor
        panel = ClipboardPanelController(store: store)
        sequence = PasteSequence(store: store, timeout: settings.sequenceTimeout)

        let defaults = settings.settings.defaults
        HotKeyCenter.shared.bind(defaultsKey: ClipboardSettings.hotkeyKey.name, defaults: defaults) { [weak self] in
            self?.panel?.toggle()
        }
        HotKeyCenter.shared.bind(defaultsKey: ClipboardSettings.sequenceHotkeyKey.name, defaults: defaults) { [weak self] in
            self?.pasteNextInSequence()
        }
    }

    public func prepareForQuit() {
        monitor?.stop()
        panel?.close()
        store?.flush()
    }

    public func settingsView() -> AnyView {
        AnyView(ClipboardSettingsView(settings: settings, store: store, startError: startError))
    }

    /// Opens the history panel (same as the hotkey).
    public func showPanel() {
        panel?.show()
    }

    /// "⇧⌘Space", or nil when the history hotkey is off.
    public var historyHotkeyText: String? { settings.hotkey?.displayString }

    /// The popover's last few entries. Clicking one copies it and calls `dismiss`.
    public func recentView(limit: Int = 3, dismiss: @escaping () -> Void) -> AnyView {
        guard let store else {
            return AnyView(RecentClipsUnavailable(message: startError ?? "Clipboard history is off."))
        }
        return AnyView(RecentClipsView(store: store, limit: limit) { entry in
            Paster.copy(entry)
            dismiss()
        })
    }

    private func pasteNextInSequence() {
        guard let sequence else { return }
        sequence.timeout = settings.sequenceTimeout
        guard let entry = sequence.next() else {
            NSSound.beep()
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        Paster.paste(entry, into: front)
    }
}
