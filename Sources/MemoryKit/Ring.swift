// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

enum MemoryColors {
    static let app = Color.blue
    static let wired = Color.orange
    static let compressed = Color(red: 1, green: 0.2, blue: 0.35)
    static let free = Color.gray.opacity(0.6)
}

/// Usage ring: App / Wired / Compressed segments over a gray track, percent in the middle.
struct UsageRing: View {
    var usage: MemoryUsage

    var body: some View {
        let total = Double(max(usage.total, 1))
        let parts: [(Double, Color)] = [(Double(usage.app) / total, MemoryColors.app),
                                        (Double(usage.wired) / total, MemoryColors.wired),
                                        (Double(usage.compressed) / total, MemoryColors.compressed)]
        ZStack {
            Circle().stroke(MemoryColors.free, lineWidth: 7)
            ForEach(0..<parts.count, id: \.self) { i in
                let from = parts[..<i].reduce(0) { $0 + $1.0 }
                Circle()
                    .trim(from: min(from, 1), to: min(from + parts[i].0, 1))
                    .stroke(parts[i].1, lineWidth: 7)
                    .rotationEffect(.degrees(-90))
            }
            Text("\(usage.percent)%").font(.system(size: 15, weight: .semibold)).monospacedDigit()
        }
        .frame(width: 62, height: 62)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memory used \(usage.percent) percent")
    }
}
