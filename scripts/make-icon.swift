// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the Pocket Owl app icon (the menu-bar owl, amber on the dark plate) and writes the AppIcon.appiconset PNGs + Contents.json.
// Run once; the output is committed:
//   swift scripts/make-icon.swift Resources/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <outdir>\n".utf8))
    exit(2)
}
let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255,
                                            CGFloat(hex & 0xFF) / 255, alpha]) ?? CGColor(gray: 0, alpha: alpha)
}

func context(_ side: Int) -> CGContext {
    guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("no context") }
    ctx.interpolationQuality = .high
    return ctx
}

/// 1024 master. Spec coordinates are top-left origin, so the context is flipped.
func master() -> CGImage {
    let ctx = context(1024)
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)

    let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
    let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
    // Shadow y+12 in top-left coordinates = -12 in the flipped CTM's device space.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: color(0x000000, 0.25))
    ctx.addPath(platePath)
    ctx.setFillColor(color(0x1B2530))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(platePath)
    ctx.clip()
    if let gradient = CGGradient(colorsSpace: space, colors: [color(0x2B3A4A), color(0x1B2530)] as CFArray, locations: [0, 1]) {
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: plate.minY), end: CGPoint(x: 0, y: plate.maxY), options: [])
    }
    ctx.restoreGState()

    func disc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ hex: UInt32) {
        ctx.setFillColor(color(hex))
        ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
    }
    // The menu-bar owl (OwlGlyph, 18 pt grid) scaled up: one solid shape, so it reads at 16 px.
    let k: CGFloat = 32, ox: CGFloat = 512 - 9 * k, oy: CGFloat = 524 - 9.2 * k
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
    let head = CGMutablePath()
    head.move(to: p(2.3, 1.7))
    head.addLine(to: p(9, 5.4))
    head.addLine(to: p(15.7, 1.7))
    head.addCurve(to: p(16.6, 9), control1: p(16.5, 3.8), control2: p(16.6, 6.2))
    head.addCurve(to: p(9, 16.7), control1: p(16.6, 13.6), control2: p(13.2, 16.7))
    head.addCurve(to: p(1.4, 9), control1: p(4.8, 16.7), control2: p(1.4, 13.6))
    head.addCurve(to: p(2.3, 1.7), control1: p(1.4, 6.2), control2: p(1.5, 3.8))
    head.closeSubpath()
    ctx.addPath(head)
    ctx.setFillColor(color(0xFFB23E))
    ctx.fillPath()
    for x: CGFloat in [6, 12] {
        let c = p(x, 9.6)
        disc(c.x, c.y, 2.45 * k, 0xFFFFFF)
        disc(c.x + 0.25 * k, c.y + 0.2 * k, 1.05 * k, 0x1B2530)
    }
    let beak = CGMutablePath()
    beak.move(to: p(8.1, 12.5)); beak.addLine(to: p(9.9, 12.5)); beak.addLine(to: p(9, 14.1)); beak.closeSubpath()
    ctx.addPath(beak)
    ctx.setFillColor(color(0x1B2530))
    ctx.fillPath()
    guard let image = ctx.makeImage() else { fatalError("no image") }
    return image
}

func write(_ image: CGImage, side: Int, name: String) throws {
    let ctx = context(side)
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    guard let scaled = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("cannot write \(name)") }
    CGImageDestinationAddImage(dest, scaled, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("cannot write \(name)") }
}

let image = master()
var entries: [String] = []
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try write(image, side: size * scale, name: name)
        entries.append("""
            { "filename" : "\(name)", "idiom" : "mac", "scale" : "\(scale)x", "size" : "\(size)x\(size)" }
        """)
    }
}
let json = "{\n  \"images\" : [\n" + entries.joined(separator: ",\n") + "\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
try json.write(to: outDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("wrote \(entries.count) icons to \(outDir.path)")
