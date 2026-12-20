// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// "Used" with a stacked bar, then App / Wired / Compressed / Free and Swap.
struct DetailRows: View {
    var usage: MemoryUsage

    var body: some View {
        VStack(spacing: 0) {
            row("Used:", usage.used, bold: true)
            StackedBar(usage: usage).frame(height: 10).padding(.vertical, 4)
            row("App:", usage.app, color: MemoryColors.app)
            row("Wired:", usage.wired, color: MemoryColors.wired)
            row("Compressed:", usage.compressed, color: MemoryColors.compressed)
            row("Free:", usage.free, color: MemoryColors.free)
            row("Swap:", usage.swapUsed, bold: true)
        }
    }

    private func row(_ title: String, _ bytes: UInt64, color: Color? = nil, bold: Bool = false) -> some View {
        HStack(spacing: 6) {
            if let color { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9) }
            Text(title)
            Spacer()
            Text(MemoryMath.format(bytes: bytes)).monospacedDigit().fontWeight(.semibold)
        }
        .font(.system(size: 12, weight: bold ? .medium : .regular))
        .frame(height: 22)
    }
}

struct StackedBar: View {
    var usage: MemoryUsage

    var body: some View {
        GeometryReader { geo in
            let total = CGFloat(max(usage.total, 1))
            HStack(spacing: 0) {
                MemoryColors.app.frame(width: geo.size.width * CGFloat(usage.app) / total)
                MemoryColors.wired.frame(width: geo.size.width * CGFloat(usage.wired) / total)
                MemoryColors.compressed.frame(width: geo.size.width * CGFloat(usage.compressed) / total)
                MemoryColors.free
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
        }
        .accessibilityHidden(true)
    }
}
