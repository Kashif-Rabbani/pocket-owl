// SPDX-License-Identifier: GPL-3.0-or-later
// Pocket Owl mark: an owl head with ear tufts and two eyes, pupils lit. Drawn in code.
// Styles are variations of the same owl, used by Keep Awake's active icon.
import AppKit

public enum OwlGlyph {
    public enum Style: String, CaseIterable, Sendable {
        /// Outlined head, lit pupils. The idle mark.
        case classic
        /// Filled head, open eyes, lit pupils.
        case solid
        /// Outlined head, one eye open, the other winking.
        case wink
        /// Outlined head, crescent-moon pupils, lit.
        case night
        /// Everything lit: filled head, open eyes, lit pupils.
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

            let eyes = [p(5.95, 9.4), p(12.05, 9.4)]
            let eyeR = 3.05 * s, pupilR = 1.35 * s
            func circle(_ c: NSPoint, _ r: CGFloat) -> NSBezierPath {
                NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
            }
            func knockOut(_ path: NSBezierPath) {
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                path.fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
            }
            func eyeRing(_ c: NSPoint, _ color: NSColor) {
                let ring = circle(c, eyeR - 0.55 * s)
                ring.lineWidth = 1.1 * s
                color.set()
                ring.stroke()
            }
            func pupil(_ c: NSPoint) {
                lit.set()
                circle(c, pupilR).fill()
            }

            switch style {
            case .classic, .wink, .night:
                base.set()
                head.stroke()
                if style == .wink {
                    eyeRing(eyes[0], base)
                    pupil(eyes[0])
                    let lid = NSBezierPath()
                    lid.move(to: NSPoint(x: eyes[1].x - 2.1 * s, y: eyes[1].y))
                    lid.curve(to: NSPoint(x: eyes[1].x + 2.1 * s, y: eyes[1].y),
                              controlPoint1: NSPoint(x: eyes[1].x - 1.2 * s, y: eyes[1].y + 1.6 * s),
                              controlPoint2: NSPoint(x: eyes[1].x + 1.2 * s, y: eyes[1].y + 1.6 * s))
                    lid.lineWidth = 1.25 * s
                    lid.lineCapStyle = .round
                    lit.set()
                    lid.stroke()
                } else {
                    for c in eyes {
                        eyeRing(c, base)
                        if style == .night {
                            // Crescent: inside the moon disc, even-odd with an offset disc.
                            let moon = circle(c, 1.7 * s)
                            NSGraphicsContext.saveGraphicsState()
                            moon.addClip()
                            let crescent = circle(c, 1.7 * s)
                            crescent.append(circle(NSPoint(x: c.x + 0.95 * s, y: c.y - 0.75 * s), 1.35 * s))
                            crescent.windingRule = .evenOdd
                            lit.set()
                            crescent.fill()
                            NSGraphicsContext.restoreGraphicsState()
                        } else {
                            pupil(c)
                        }
                    }
                }
            case .solid, .glow:
                (style == .glow ? lit : base).set()
                head.fill()
                for c in eyes { knockOut(circle(c, eyeR - 0.5 * s)) }
                for c in eyes { pupil(c) }
            }
            let beak = NSBezierPath()
            beak.move(to: p(8.1, 12.5))
            beak.line(to: p(9.9, 12.5))
            beak.line(to: p(9, 14.1))
            beak.close()
            if style == .solid || style == .glow { knockOut(beak) } else { base.set(); beak.fill() }
            return true
        }
        image.isTemplate = tint == nil
        image.accessibilityDescription = "Pocket Owl"
        return image
    }
}
