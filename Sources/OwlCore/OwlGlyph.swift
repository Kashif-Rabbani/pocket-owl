// SPDX-License-Identifier: GPL-3.0-or-later
// Pocket Owl mark: an owl head with ear tufts, big round eyes and a beak. Drawn in code.
// The menu bar shows it untinted while idle and in the chosen color while Keep Awake runs.
import AppKit

public enum OwlGlyph {
    public enum Style: String, CaseIterable, Sendable {
        /// Filled head. Untinted: see-through eyes (the idle mark). Tinted: head in the tint, white eyes.
        case solid
        /// Outlined head, eyes in the tint.
        case outline
    }

    /// Geometry on an 18 pt square, scaled to `size`.
    /// `tint` nil: template image (the menu bar colors it). Otherwise the lit parts use `tint`
    /// and the rest `labelColor`, resolved at draw time so it follows the menu bar's appearance.
    public static func image(size: CGFloat = 18, style: Style = .solid, tint: NSColor? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            let s = size / 18
            let base = tint == nil ? NSColor.black : NSColor.labelColor
            let lit = tint ?? .black
            func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * s, y: y * s) }
            // Horned-owl silhouette: ear tufts, a V brow between them, a wide rounded body.
            let head = NSBezierPath()
            head.move(to: p(2.3, 1.7))                                         // left tuft
            head.line(to: p(9, 5.4))                                           // brow
            head.line(to: p(15.7, 1.7))                                        // right tuft
            head.curve(to: p(16.6, 9), controlPoint1: p(16.5, 3.8), controlPoint2: p(16.6, 6.2))
            head.curve(to: p(9, 16.7), controlPoint1: p(16.6, 13.6), controlPoint2: p(13.2, 16.7))
            head.curve(to: p(1.4, 9), controlPoint1: p(4.8, 16.7), controlPoint2: p(1.4, 13.6))
            head.curve(to: p(2.3, 1.7), controlPoint1: p(1.4, 6.2), controlPoint2: p(1.5, 3.8))
            head.close()
            head.lineJoinStyle = .round
            head.lineWidth = 1.25 * s

            // Big solid eyes, no rings: they must read at 18 pt in the menu bar.
            let eyes = [p(6, 9.6), p(12, 9.6)]
            let eyeR = 2.45 * s
            func circle(_ c: NSPoint, _ r: CGFloat) -> NSBezierPath {
                NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            }
            func knockOut(_ path: NSBezierPath) {
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                path.fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
            }
            head.lineWidth = 1.5 * s

            switch style {
            case .solid:
                lit.set()
                head.fill()
                eyes.forEach { knockOut(circle($0, eyeR)) }
                if tint != nil {
                    NSColor.white.set()
                    eyes.forEach { circle($0, eyeR).fill() }
                }
            case .outline:
                base.set()
                head.stroke()
                lit.set()
                eyes.forEach { circle($0, eyeR).fill() }
            }
            let beak = NSBezierPath()
            beak.move(to: p(8.1, 12.5))
            beak.line(to: p(9.9, 12.5))
            beak.line(to: p(9, 14.1))
            beak.close()
            if style == .solid { knockOut(beak); if tint != nil { NSColor.white.set(); beak.fill() } } else { base.set(); beak.fill() }
            return true
        }
        image.isTemplate = tint == nil
        image.accessibilityDescription = "Pocket Owl"
        return image
    }
}
