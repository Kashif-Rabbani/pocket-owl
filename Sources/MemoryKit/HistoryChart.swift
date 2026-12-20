// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// Filled area chart of used fraction (0...1), oldest on the left, newest at the right edge.
struct HistoryChart: View {
    var values: [Double]
    var capacity: Int

    var body: some View {
        Canvas { ctx, size in
            guard values.count > 1 else { return }
            let step = size.width / CGFloat(max(capacity - 1, 1))
            let x0 = size.width - step * CGFloat(values.count - 1)
            var area = Path()
            area.move(to: CGPoint(x: x0, y: size.height))
            for (i, v) in values.enumerated() {
                area.addLine(to: CGPoint(x: x0 + step * CGFloat(i), y: size.height * (1 - min(max(v, 0), 1))))
            }
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.closeSubpath()
            ctx.fill(area, with: .color(MemoryColors.app.opacity(0.85)))
        }
        .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.08)))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .frame(height: 90)
        .accessibilityLabel("Usage history")
    }
}
