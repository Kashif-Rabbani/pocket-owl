// SPDX-License-Identifier: GPL-3.0-or-later
// F5 facade. Takes the window-management lifecycle from Rectangle's AppDelegate
// (MIT, (c) Ryan Hanson): config load, Accessibility wait, manager creation, MacTiling check.
import AppKit
import NookCore
import SwiftUI

@MainActor
public final class WindowFeature {
    public static let shared = WindowFeature()

    private var started = false
    private var windowManager: WindowManager?
    private var shortcutManager: ShortcutManager?
    private var applicationToggle: ApplicationToggle?
    private var snappingManager: SnappingManager?
    private var titleBarManager: TitleBarManager?
    private var greenButtonManager: GreenButtonManager?
    private var newWindowActionManager: NewWindowActionManager?
    private var configObserver: NSObjectProtocol?

    private init() {}

    /// Loads a pending config file, then waits for Accessibility before creating the managers.
    public func start() {
        guard !started else { return }
        started = true
        Defaults.loadFromSupportDir()
        configObserver = Notification.Name.configImported.onPost { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadAfterImport() }
        }
        if !Permissions.accessibilityTrusted { Permissions.requestAccessibility() }
        Permissions.whenAccessibilityGranted { [weak self] in self?.accessibilityTrusted() }
    }

    /// Releases hotkeys and the snapping event tap.
    public func stop() {
        shortcutManager?.unbindShortcuts()
        Notification.Name.windowSnapping.post(object: false)
    }

    /// Shortcuts, Snap Areas, Behavior, Window Settings.
    public func settingsTabs() -> [SettingsTab] {
        [
            SettingsTab(title: "Shortcuts", symbol: "keyboard") { ShortcutsViewController() },
            SettingsTab(title: "Snap Areas", symbol: "rectangle.split.2x2") { SnapAreaSettingsViewController() },
            SettingsTab(title: "Behavior", symbol: "slider.horizontal.3") { BehaviorSettingsViewController() },
            SettingsTab(title: "Window Settings", symbol: "macwindow") { AppSettingsViewController() },
        ]
    }

    /// The popover's 6x2 grid, in display order.
    static let quickLayoutActions: [WindowAction] = [
        .leftHalf, .rightHalf, .topHalf, .bottomHalf, .maximize, .almostMaximize,
        .topLeft, .topRight, .bottomLeft, .bottomRight, .center, .restore,
    ]

    /// Popover grid. `target` returns the app that was frontmost before the popover opened.
    public func quickLayoutView(target: @escaping () -> pid_t?, openShortcuts: @escaping () -> Void) -> AnyView {
        AnyView(QuickLayoutView(actions: Self.quickLayoutActions, target: target, openShortcuts: openShortcuts) { [weak self] action, pid in
            _ = self?.perform(action, onPID: pid)
        })
    }

    /// A pid the popover may act on: not nil, not invalid and never Nook itself.
    nonisolated static func validTarget(_ pid: pid_t?, ownPID: pid_t = ProcessInfo.processInfo.processIdentifier) -> pid_t? {
        guard let pid, pid > 0, pid != ownPID else { return nil }
        return pid
    }

    /// Runs `action` on the focused (else first) window of `pid`. Needs Accessibility.
    /// Keeps focus where it is so the popover stays open. Returns false when nothing ran.
    @discardableResult
    func perform(_ action: WindowAction, onPID pid: pid_t?) -> Bool {
        guard let pid = Self.validTarget(pid), Permissions.accessibilityTrusted, let windowManager else { return false }
        let app = AccessibilityElement(pid)
        guard let window = app.focusedWindowElement ?? app.windowElements?.first else { return false }
        windowManager.execute(ExecutionParameters(action, windowElement: window, source: .menuItem, preservesFocus: true))
        return true
    }

    /// Fitting beside a snapped window is the only move delegate left (cooperative resize is dropped).
    nonisolated static func moveDelegateProviders() -> [WindowManagerDelegateProvider] {
        [SnappedWindowFitProvider()]
    }

    private func accessibilityTrusted() {
        guard windowManager == nil else { return }
        let windowManager = WindowManager(delegateProviders: Self.moveDelegateProviders())
        let shortcutManager = ShortcutManager(windowManager: windowManager)
        self.windowManager = windowManager
        self.shortcutManager = shortcutManager
        applicationToggle = ApplicationToggle(shortcutManager: shortcutManager)
        snappingManager = SnappingManager()
        titleBarManager = TitleBarManager()
        greenButtonManager = GreenButtonManager()
        newWindowActionManager = NewWindowActionManager()
        MacTilingDefaults.checkForBuiltInTiling(skipIfAlreadyNotified: true)
    }

    /// Settings can be imported before Accessibility is granted; the managers read them when created.
    private func reloadAfterImport() {
        guard let applicationToggle, let shortcutManager, let snappingManager else { return }
        applicationToggle.reloadFromDefaults()
        shortcutManager.reloadFromDefaults()
        snappingManager.reloadFromDefaults()
    }
}
