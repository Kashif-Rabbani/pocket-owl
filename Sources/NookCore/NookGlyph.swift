// SPDX-License-Identifier: GPL-3.0-or-later
// Nook mark: three snapped tiles, the bottom-right one lit. Drawn in code (DESIGN-v2 section 4).
// Styles are variations of the same three tiles, used by Keep Awake's active icon.
import AppKit

public enum NookGlyph {
    public enum Style: String, CaseIterable, Sendable {
        /// Outlined tiles, bottom-right lit. The idle mark.
        case classic
        /// All three tiles filled, bottom-right lit.
        case solid
        /// Tall tile is a meter about 60% full, as in the app icon.
        case meter
        /// Top-right tile becomes a crescent moon, lit.
        case night
        /// Every tile lit.
        case glow
    }

    /// Geometry on an 18 pt square, scaled to `size`.
    /// `tint` nil: template image (the menu bar colors it). Otherwise the lit parts use `tint`
    /// and the rest `labelColor`, resolved at draw time so it follows the menu bar's appearance.
    public static func image(size: CGFloat = 18, style: Style = .classic, tint: NSColor? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            let s = size / 18
            let base = tint == nil ? NSColor.black : NSColor.labelColor
            let lit = tint ?? .black
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
                NSRect(x: x * s, y: y * s, width: w * s, height: h * s)
            }
            func tile(_ r: NSRect) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: 1.5 * s, yRadius: 1.5 * s) }
            func stroke(_ r: NSRect, _ color: NSColor) {
                let path = tile(r.insetBy(dx: 0.625 * s, dy: 0.625 * s))
                path.lineWidth = 1.25 * s
                color.set()
                path.stroke()
            }
            /// Same inset as `stroke`, so a filled tile matches an outlined one's path.
            func fill(_ r: NSRect, _ color: NSColor) {
                color.set()
                tile(r.insetBy(dx: 0.625 * s, dy: 0.625 * s)).fill()
            }
            let tall = rect(1.375, 1.875, 7.25, 14.25)
            let topRight = rect(9.125, 1.875, 7.5, 7)
            let bottomRight = rect(9.125, 9.125, 7.5, 7)

            switch style {
            case .classic:
                stroke(tall, base)
                stroke(topRight, base)
                fill(bottomRight, lit)
            case .solid:
                fill(tall, base)
                fill(topRight, base)
                fill(bottomRight, lit)
            case .meter:
                stroke(tall, base)
                // Inner bar clear of the outline: 0.75 pt gap inside the 1.25 pt stroke.
                let inner = tall.insetBy(dx: 2 * s, dy: 2 * s)
                base.set()
                NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY + inner.height * 0.4,
                                                 width: inner.width, height: inner.height * 0.6),
                             xRadius: 0.75 * s, yRadius: 0.75 * s).fill()
                stroke(topRight, base)
                fill(bottomRight, lit)
            case .night:
                stroke(tall, base)
                stroke(bottomRight, base)
                lit.set()
                let moon = NSRect(x: topRight.midX - 3.4 * s, y: topRight.midY - 3.4 * s, width: 6.8 * s, height: 6.8 * s)
                NSBezierPath(ovalIn: moon).fill()
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                NSBezierPath(ovalIn: moon.offsetBy(dx: 2.4 * s, dy: -1.8 * s).insetBy(dx: 0.4 * s, dy: 0.4 * s)).fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
            case .glow:
                fill(tall, lit)
                fill(topRight, lit)
                fill(bottomRight, lit)
            }
            return true
        }
        image.isTemplate = tint == nil
        image.accessibilityDescription = "Nook"
        return image
    }
}
