// SPDX-License-Identifier: GPL-3.0-or-later
// Layout follows the Stats RAM popup (gauge + ring, history, details, top processes).
import AppKit
import SwiftUI

/// The popover behind status item #2. top sampling runs only while it is shown.
@MainActor
final class RAMPopover: NSObject, NSPopoverDelegate {
    private let popover = NSPopover()
    private let model: MemoryModel

    init(model: MemoryModel) {
        self.model = model
        super.init()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        let host = NSHostingController(rootView: RAMPopoverView(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
    }

    @objc func toggle(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            show(relativeTo: sender)
        }
    }

    func show(relativeTo view: NSView) {
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func close() {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverWillShow(_ notification: Notification) { model.sampler.start() }
    func popoverDidClose(_ notification: Notification) { model.popupClosed() }
}

struct RAMPopoverView: View {
    @ObservedObject var model: MemoryModel

    var body: some View {
        VStack(spacing: 0) {
            Text("RAM").font(.system(size: 15, weight: .semibold)).padding(.vertical, 8)
            if let usage = model.usage {
                HStack {
                    Spacer()
                    PressureGauge(pressure: usage.pressure, percent: usage.pressurePercent)
                    Spacer()
                    UsageRing(usage: usage)
                    Spacer()
                }
                .padding(.bottom, 4)
                SectionHeader("Usage history")
                HistoryChart(values: model.history.values, capacity: model.history.capacity)
                SectionHeader("Details")
                DetailRows(usage: usage)
            } else {
                Text("Memory statistics unavailable").foregroundStyle(.secondary).padding()
            }
            SectionHeader("Top processes")
            ProcessList(model: model)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
        .frame(width: 280)
    }
}

private struct SectionHeader: View {
    var title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .medium))
            .kerning(0.6)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .accessibilityAddTraits(.isHeader)
    }
}
