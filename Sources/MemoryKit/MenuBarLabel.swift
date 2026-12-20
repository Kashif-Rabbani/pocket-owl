// SPDX-License-Identifier: GPL-3.0-or-later
// Layout follows the Stats "Mini" widget: small label over the value.
import AppKit

/// Status item #2: a two-line template image, "RAM" (7 pt) over "81%" (11 pt).
@MainActor
final class MenuBarLabel {
    let item: NSStatusItem

    init() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageOnly
        update(percent: nil)
    }

    func update(percent: Int?) {
        item.button?.image = Self.image(percent: percent)
        let text = percent.map { "RAM \($0)%" } ?? "RAM"
        item.button?.setAccessibilityLabel(text)
        item.button?.toolTip = text
    }

    static func image(percent: Int?) -> NSImage {
        let label = NSAttributedString(string: "RAM", attributes: [.font: NSFont.systemFont(ofSize: 7, weight: .regular),
                                                                    .foregroundColor: NSColor.black])
        let value = NSAttributedString(string: percent.map { "\($0)%" } ?? "--",
                                       attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium),
                                                    .foregroundColor: NSColor.black])
        let width = ceil(max(label.size().width, value.size().width))
        let image = NSImage(size: NSSize(width: width, height: 22), flipped: true) { _ in
            label.draw(at: NSPoint(x: 0, y: 1))
            value.draw(at: NSPoint(x: 0, y: 8))
            return true
        }
        image.isTemplate = true
        return image
    }
}
