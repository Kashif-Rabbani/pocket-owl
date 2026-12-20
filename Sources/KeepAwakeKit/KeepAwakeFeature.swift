// SPDX-License-Identifier: GPL-3.0-or-later
// Keep Awake facade (signatures frozen in PLAN.md section 1).
import AppKit
import Combine
import NookCore
import SwiftUI

@MainActor
public final class KeepAwakeFeature: ObservableObject {
    public static let shared = KeepAwakeFeature()

    /// nil = idle; tinted image when active.
    @Published public private(set) var activeIcon: NSImage?

    private var started = false
    private var cancellables: Set<AnyCancellable> = []

    private init() {}

    private var manager: KeepAwakeManager { .shared }
    private var prefs: KeepAwakeSettings { .shared }

    public func start() {
        guard !started else { return }
        started = true
        let manager = manager
        let prefs = prefs
        // Resets a stale SleepDisabled left by a crash, then resumes or starts a session.
        manager.recoverIfNeeded {
            manager.activateOnLaunchIfNeeded()
        }
        manager.$isActive
            .combineLatest(prefs.objectWillChange.map { _ in () }.prepend(()))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] active, _ in
                MainActor.assumeIsolated { self?.refreshIcon(active: active) }
            }
            .store(in: &cancellables)
        HotKeyCenter.shared.bind(defaultsKey: KeepAwakeKeys.hotkey.name, defaults: prefs.store.defaults) {
            manager.toggle()
        }
    }

    /// Ends the session (released assertions, lid sleep restored synchronously).
    public func prepareForQuit() {
        guard started else { return }
        HotKeyCenter.shared.unbind(defaultsKey: KeepAwakeKeys.hotkey.name)
        manager.deactivate(reason: .quit)
    }

    public func panelView() -> AnyView {
        AnyView(KeepAwakePanel(awake: manager, prefs: prefs))
    }

    public func settingsView() -> AnyView {
        AnyView(KeepAwakeSettingsView(awake: manager, prefs: prefs))
    }

    private var lastIconState: String?

    private func refreshIcon(active: Bool) {
        let icon = prefs[KeepAwakeKeys.activeIcon]
        let tint = prefs[KeepAwakeKeys.iconTint]
        let state = active ? icon.rawValue + "/" + tint.rawValue : nil
        guard state != lastIconState else { return }
        lastIconState = state
        activeIcon = Self.menuBarIcon(active: active, icon: icon, tint: tint)
    }

    /// The status-item image: nil while idle; the chosen SF Symbol while active,
    /// tinted with the chosen color, or a template image for "No color".
    static func menuBarIcon(active: Bool, icon: KeepAwakeActiveIcon, tint: KeepAwakeIconTint) -> NSImage? {
        guard active else { return nil }
        return symbolImage(icon: icon, tint: tint, pointSize: 15)
    }

    static func symbolImage(icon: KeepAwakeActiveIcon, tint: KeepAwakeIconTint, pointSize: CGFloat) -> NSImage? {
        guard let base = NSImage(systemSymbolName: icon.symbol, accessibilityDescription: "Keep Awake on: \(icon.title)")
        else { return nil }
        var config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        if let color = tint.color {
            config = config.applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        }
        guard let image = base.withSymbolConfiguration(config) else { return nil }
        image.isTemplate = tint.color == nil
        return image
    }
}
