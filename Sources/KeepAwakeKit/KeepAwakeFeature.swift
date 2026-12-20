// SPDX-License-Identifier: GPL-3.0-or-later
// Keep Awake facade (signatures frozen in PLAN.md section 1).
import AppKit
import Combine
import OwlCore
import SwiftUI

@MainActor
public final class KeepAwakeFeature: ObservableObject {
    public static let shared = KeepAwakeFeature()

    /// nil = idle; tinted image when active.
    @Published public private(set) var activeIcon: NSImage?
    /// Popover header text: "Awake · 42m left" or "Awake" while active, nil while idle.
    @Published public private(set) var statusText: String?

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
        manager.$isActive.combineLatest(manager.$endDate)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in MainActor.assumeIsolated { self?.refreshStatus() } }
            .store(in: &cancellables)
        // Keeps "42m left" current; assigns only when the text changes.
        let timer = Timer(timeInterval: 15, repeats: true) { _ in
            MainActor.assumeIsolated { KeepAwakeFeature.shared.refreshStatus() }
        }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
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

    private func refreshStatus() {
        let text = manager.isActive ? Self.statusText(active: true, endDate: manager.endDate, now: Date()) : nil
        if text != statusText { statusText = text }
    }

    /// "Idle", "Awake", "Awake · 42m left" or "Awake · 1h 05m left". Partial minutes round up.
    public static func statusText(active: Bool, endDate: Date?, now: Date) -> String {
        guard active else { return "Idle" }
        guard let endDate else { return "Awake" }
        let remaining = endDate.timeIntervalSince(now)
        let minutes = remaining.isFinite ? max(0, Int((remaining / 60).rounded(.up))) : 0
        let left = minutes < 60 ? "\(minutes)m" : String(format: "%dh %02dm", minutes / 60, minutes % 60)
        return "Awake · \(left) left"
    }

    private func refreshIcon(active: Bool) {
        let icon = prefs[KeepAwakeKeys.activeIcon]
        let tint = prefs[KeepAwakeKeys.iconTint]
        let state = active ? icon.rawValue + "/" + tint.rawValue : nil
        guard state != lastIconState else { return }
        lastIconState = state
        activeIcon = Self.menuBarIcon(active: active, icon: icon, tint: tint)
    }

    /// The status-item image: nil while idle; the chosen icon while active,
    /// tinted with the chosen color, or a template image for "No color".
    static func menuBarIcon(active: Bool, icon: KeepAwakeActiveIcon, tint: KeepAwakeIconTint) -> NSImage? {
        guard active else { return nil }
        return iconImage(icon: icon, tint: tint, pointSize: 15)
    }

    /// `pointSize` is the SF Symbol size; the Pocket Owl mark is drawn on a square `pointSize * 1.2` wide.
    static func iconImage(icon: KeepAwakeActiveIcon, tint: KeepAwakeIconTint, pointSize: CGFloat) -> NSImage? {
        let description = "Keep Awake on: \(icon.title)"
        if let style = icon.glyphStyle {
            let image = OwlGlyph.image(size: (pointSize * 1.2).rounded(), style: style, tint: tint.color)
            image.accessibilityDescription = description
            return image
        }
        guard let symbol = icon.symbol,
              let base = NSImage(systemSymbolName: symbol, accessibilityDescription: description)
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
