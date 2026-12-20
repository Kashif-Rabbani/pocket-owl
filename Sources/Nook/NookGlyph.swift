// SPDX-License-Identifier: GPL-3.0-or-later
// Nook mark: three snapped tiles, the bottom-right one lit. Drawn in code (DESIGN-v2 section 4).
import AppKit

enum NookGlyph {
    /// Template image; the geometry is defined on an 18 pt square and scaled to `size`.
    static func image(size: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            let s = size / 18
            func tile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSBezierPath {
                NSBezierPath(roundedRect: NSRect(x: x * s, y: y * s, width: w * s, height: h * s),
                             xRadius: 1.5 * s, yRadius: 1.5 * s)
            }
            NSColor.black.set()
            for path in [tile(2, 2.5, 6, 13), tile(9.75, 2.5, 6.25, 5.75)] {
                path.lineWidth = 1.25 * s
                path.stroke()
            }
            tile(9.75, 9.75, 6.25, 5.75).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Nook"
        return image
    }
}
