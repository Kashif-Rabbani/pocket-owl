// SPDX-License-Identifier: GPL-3.0-or-later
// Memory card for the Pocket Owl popover. Original Pocket Owl code, 2026.
import SwiftUI

struct MemoryCard: View {
    @ObservedObject var model: MemoryModel
    let details: () -> Void
    let setVisible: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                badge
                VStack(alignment: .leading, spacing: 4) {
                    if let usage = model.usage {
                        PressureBar(fraction: usage.fraction, pressure: usage.pressure)
                        Text(MemoryMath.summary(usage))
                            .font(.system(size: 10.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Memory statistics unavailable")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Button("Details ›", action: details)
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Show RAM in menu bar").font(.system(size: 11.5, weight: .medium))
                    Spacer()
                    Toggle("Show RAM in menu bar", isOn: Binding(get: { model.menuBarItemVisible }, set: setVisible))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .labelsHidden()
                }
                Text(model.menuBarItemVisible ? "This is Pocket Owl's RAM item in the menu bar." : "Hidden. Open details from here.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
    }

    /// The menu-bar item's own two-line image, so the card reads as "that item".
    private var badge: some View {
        let percent = model.usage?.percent
        return Image(nsImage: MenuBarLabel.image(percent: percent))
            .renderingMode(.template)
            .foregroundStyle(.primary)
            .frame(width: 34, height: 26)
            .background(Capsule().fill(Color.primary.opacity(0.10)))
            .accessibilityElement()
            .accessibilityLabel(percent.map { "Pocket Owl RAM menu bar item, \($0) percent" } ?? "Pocket Owl RAM menu bar item")
    }
}

private struct PressureBar: View {
    let fraction: Double
    let pressure: MemoryPressure

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(color).frame(width: max(3, proxy.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel("Memory used")
        .accessibilityValue("\(Int((fraction * 100).rounded())) percent")
    }

    private var color: Color {
        switch pressure {
        case .normal: .accentColor
        case .warning: .yellow
        case .critical: .red
        }
    }
}
