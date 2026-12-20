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
        /// Filled head, one eye open, the other winking.
        case wink
        /// Filled head, crescent-moon eyes: a night owl.
        case night
        /// Filled head, eyes with dark pupils.
        case look
        /// No head: just the eyes and beak, in the tint.
        case eyes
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
            /// Facial parts on a filled head: see-through when untinted, white when tinted.
            func face(_ draw: () -> Void) {
                NSGraphicsContext.current?.compositingOperation = .destinationOut
                NSColor.black.set()
                draw()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                if tint != nil {
                    NSColor.white.set()
                    draw()
                }
            }
            head.lineWidth = 1.5 * s
            let beak = NSBezierPath()
            beak.move(to: p(8.1, 12.5))
            beak.line(to: p(9.9, 12.5))
            beak.line(to: p(9, 14.1))
            beak.close()
            let bothEyes = NSBezierPath()
            eyes.forEach { bothEyes.append(circle($0, eyeR)) }

            switch style {
            case .outline:
                base.set()
                head.stroke()
                beak.fill()
                lit.set()
                bothEyes.fill()
            case .eyes:
                // No head to frame them: larger eyes and beak fill the square.
                lit.set()
                for c in [p(4.9, 8), p(13.1, 8)] {
                    let ring = circle(c, 3.25 * s)
                    ring.lineWidth = 1.7 * s
                    ring.stroke()
                    circle(c, 1.5 * s).fill()
                }
                let big = NSBezierPath()
                big.move(to: p(7.6, 12.9))
                big.line(to: p(10.4, 12.9))
                big.line(to: p(9, 15.6))
                big.close()
                big.fill()
            case .solid, .look:
                lit.set()
                head.fill()
                face { bothEyes.fill(); beak.fill() }
                if style == .look {
                    (tint == nil ? NSColor.black : NSColor(white: 0.12, alpha: 1)).set()
                    eyes.forEach { circle(NSPoint(x: $0.x + 0.35 * s, y: $0.y + 0.2 * s), 1.15 * s).fill() }
                }
            case .wink:
                lit.set()
                head.fill()
                let lid = NSBezierPath()
                lid.move(to: NSPoint(x: eyes[1].x - 2.2 * s, y: eyes[1].y - 0.3 * s))
                lid.curve(to: NSPoint(x: eyes[1].x + 2.2 * s, y: eyes[1].y - 0.3 * s),
                          controlPoint1: NSPoint(x: eyes[1].x - 1.2 * s, y: eyes[1].y + 1.9 * s),
                          controlPoint2: NSPoint(x: eyes[1].x + 1.2 * s, y: eyes[1].y + 1.9 * s))
                lid.lineWidth = 1.7 * s
                lid.lineCapStyle = .round
                face { circle(eyes[0], eyeR).fill(); lid.stroke(); beak.fill() }
            case .night:
                lit.set()
                head.fill()
                // Crescents: inside each eye disc, even-odd with an offset disc.
                let crescents = NSBezierPath()
                for c in eyes {
                    crescents.append(circle(c, eyeR))
                    crescents.append(circle(NSPoint(x: c.x + 1.3 * s, y: c.y - 1.05 * s), 2.05 * s))
                }
                crescents.windingRule = .evenOdd
                face {
                    NSGraphicsContext.saveGraphicsState()
                    bothEyes.addClip()
                    crescents.fill()
                    NSGraphicsContext.restoreGraphicsState()
                    beak.fill()
                }
            }
            return true
        }
        image.isTemplate = tint == nil
        image.accessibilityDescription = "Pocket Owl"
        return image
    }
}
