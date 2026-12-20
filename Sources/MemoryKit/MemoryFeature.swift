// SPDX-License-Identifier: GPL-3.0-or-later
// Facade (PLAN.md section 1). Owns status item #2 ("RAM 81%") and its popover.
import AppKit
import OwlCore
import SwiftUI

@MainActor
public final class MemoryFeature {
    public static let shared = MemoryFeature()

    private let model = MemoryModel()
    private var label: MenuBarLabel?
    private var popover: RAMPopover?
    private var timer: Timer?
    private var dismissHost: (() -> Void)?
    private let settings: OwlCore.Settings

    /// "Show RAM in menu bar". Non-bool stored values fall back to on.
    nonisolated static let showMenuBarItemKey = SettingKey<Bool>.bool("memory.showMenuBarItem", default: true)

    private init(settings: OwlCore.Settings = .shared) {
        self.settings = settings
        model.menuBarItemVisible = settings[Self.showMenuBarItemKey]
    }

    public var isMenuBarItemVisible: Bool { model.menuBarItemVisible }

    /// Hides or shows status item #2 live and persists the choice. The item stays alive while hidden.
    public func setMenuBarItemVisible(_ visible: Bool) {
        if !visible { popover?.close() }
        settings[Self.showMenuBarItemKey] = visible
        model.menuBarItemVisible = visible
        label?.item.isVisible = visible
    }

    /// Memory card for the Pocket Owl popover. `anchor` is Pocket Owl's own status button, used while item #2 is hidden.
    public func compactView(anchor: @escaping () -> NSView?, dismiss: @escaping () -> Void) -> AnyView {
        dismissHost = dismiss
        return AnyView(MemoryCard(model: model, details: { [weak self] in self?.showDetails(anchoredTo: anchor()) },
                                  setVisible: { [weak self] in self?.setMenuBarItemVisible($0) }))
    }

    /// Opens the RAM popup on item #2 when visible, else on `fallback`. Closes the Pocket Owl popover first.
    public func showDetails(anchoredTo fallback: NSView?) {
        let visible = model.menuBarItemVisible
        dismissHost?()
        DispatchQueue.main.async { [weak self] in
            guard let self, let view = visible ? self.label?.item.button : fallback else { return }
            self.popover?.show(relativeTo: view)
        }
    }

    /// Owns status item #2 and its popover. Idempotent.
    public func start() {
        guard label == nil else { return }
        let label = MenuBarLabel()
        let popover = RAMPopover(model: model)
        label.item.button?.target = popover
        label.item.button?.action = #selector(RAMPopover.toggle(_:))
        label.item.isVisible = model.menuBarItemVisible
        self.label = label
        self.popover = popover
        tick()
        let timer = Timer(timeInterval: 2, repeats: true) { _ in
            MainActor.assumeIsolated { MemoryFeature.shared.tick() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let usage = MemoryReader.read() else {
            label?.update(percent: nil)
            return
        }
        model.record(usage)
        label?.update(percent: usage.percent)
    }
}
