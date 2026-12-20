// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import ClipboardKit
import KeepAwakeKit
import MemoryKit
import OwlCore
import WindowKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let log = Log.make("app")
    private var statusItem: StatusItemController?
    private var quitHooksRan = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !Self.anotherInstanceRunning() else {
            log.notice("another instance is running; exiting")
            NSApp.terminate(nil)
            return
        }
        KeepAwakeFeature.shared.start()
        statusItem = StatusItemController()  // item #1
        MemoryFeature.shared.start()         // item #2
        ClipboardFeature.shared.openSettings = { SettingsWindowController.shared.show(tab: "Clipboard") }
        ClipboardFeature.shared.start()
        WindowFeature.shared.start()         // requests Accessibility itself
    }

    /// Dock icon clicked (only shown when "Show in Dock" is on): open Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { SettingsWindowController.shared.show() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Runs for footer Quit, logout and shutdown. Skipped when another instance made us exit early.
        guard statusItem != nil, !quitHooksRan else { return }
        quitHooksRan = true
        KeepAwakeFeature.shared.prepareForQuit()
        ClipboardFeature.shared.prepareForQuit()
        WindowFeature.shared.stop()
    }

    /// True when another process with our bundle identifier is already running.
    /// Unbundled runs (`swift run`) have no identifier and skip the check.
    static func anotherInstanceRunning() -> Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        let me = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .contains { $0.processIdentifier != me && !$0.isTerminated }
    }
}
