// SPDX-License-Identifier: GPL-3.0-or-later
// Derived from vorssaint-utils (GPL-3.0-or-later): usage bar and card layout
// (UI/MenuPanel/DiskSection.swift). Rewritten for Nook, 2026.
import SwiftUI

/// "Disk usage" card: name, % bar, used / total, available, purgeable, "Analyze storage".
struct DiskCard: View {
    let onAnalyze: () -> Void
    @State private var disk: DiskCapacity?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Disk usage")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            if let disk {
                VStack(alignment: .leading, spacing: 5) {
                    Label(disk.name, systemImage: "internaldrive")
                        .font(.system(size: 13, weight: .semibold))
                    UsageBar(fraction: disk.usedFraction)
                    HStack(spacing: 6) {
                        Text("\(Int((disk.usedFraction * 100).rounded()))% used")
                        Spacer()
                        Text("\(Bytes.format(disk.available)) available")
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        Text("\(Bytes.format(disk.used)) / \(Bytes.format(disk.total))")
                        if disk.purgeable >= 500_000_000 {
                            Spacer()
                            Text("\(Bytes.format(disk.purgeable)) purgeable")
                        }
                    }
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                }
            } else {
                Text("Disk information unavailable").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Button(action: onAnalyze) {
                Label("Analyze storage", systemImage: "magnifyingglass")
            }
            .controlSize(.small)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
        .task {
            // Refresh while visible; stops when the popover closes.
            while !Task.isCancelled {
                disk = DiskCapacity.read()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

struct UsageBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(color)
                    .frame(width: max(3, proxy.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel("Disk used")
        .accessibilityValue("\(Int((fraction * 100).rounded())) percent")
    }

    private var color: Color {
        switch fraction {
        case ..<0.75: return .accentColor
        case ..<0.9: return .yellow
        default: return .red
        }
    }
}
