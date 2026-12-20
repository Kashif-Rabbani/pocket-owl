// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// Memory-pressure dial: green/yellow/orange/red arc, a needle, and the level label.
struct PressureGauge: View {
    var pressure: MemoryPressure
    var percent: Int?

    private static let start = 160.0, sweep = 220.0
    private static let colors: [Color] = [.green, .yellow, .orange, .red]

    var body: some View {
        VStack(spacing: 2) {
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height * 0.62)
                let r = min(size.width / 2, size.height * 0.62) - 4
                let seg = Self.sweep / Double(Self.colors.count)
                for (i, color) in Self.colors.enumerated() {
                    let a = Self.start + seg * Double(i)
                    ctx.stroke(Self.arc(c, r, from: a, to: a + seg), with: .color(color), lineWidth: 5)
                }
                let angle = (Self.start + Self.sweep * pressure.needle(percent: percent)) * .pi / 180
                var needle = Path()
                needle.move(to: c)
                needle.addLine(to: CGPoint(x: c.x + cos(angle) * (r - 6), y: c.y + sin(angle) * (r - 6)))
                ctx.stroke(needle, with: .color(.accentColor), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            .frame(width: 70, height: 44)
            Text(pressure.label).font(.system(size: 11, weight: .semibold))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memory pressure \(pressure.label)")
    }

    /// Angles in degrees, y down, increasing clockwise (so 160 -> 380 passes over the top).
    static func arc(_ c: CGPoint, _ r: CGFloat, from: Double, to: Double) -> Path {
        var p = Path()
        let steps = 24
        for i in 0...steps {
            let t = (from + (to - from) * Double(i) / Double(steps)) * .pi / 180
            let pt = CGPoint(x: c.x + cos(t) * r, y: c.y + sin(t) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}
