// SPDX-License-Identifier: GPL-3.0-or-later
// Facade (PLAN.md section 1). Owns status item #2 ("RAM 81%") and its popover.
import AppKit
import NookCore

@MainActor
public final class MemoryFeature {
    public static let shared = MemoryFeature()

    private let model = MemoryModel()
    private var label: MenuBarLabel?
    private var popover: RAMPopover?
    private var timer: Timer?

    private init() {}

    /// Owns status item #2 and its popover. Idempotent.
    public func start() {
        guard label == nil else { return }
        let label = MenuBarLabel()
        let popover = RAMPopover(model: model)
        label.item.button?.target = popover
        label.item.button?.action = #selector(RAMPopover.toggle(_:))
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
