// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the Pocket Owl app icon (an owl peeking out of a pocket) and writes the AppIcon.appiconset PNGs + Contents.json.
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

    func box(_ rect: CGRect, _ hex: UInt32, radius: CGFloat = 48) {
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(color(hex))
        ctx.fillPath()
    }
    func disc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ hex: UInt32) {
        ctx.setFillColor(color(hex))
        ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r))
    }
    // Owl head with ear tufts, peeking out of a pocket.
    let head = CGMutablePath()
    head.move(to: CGPoint(x: 280, y: 226))                                   // left tuft
    head.addLine(to: CGPoint(x: 512, y: 372))                                // V brow
    head.addLine(to: CGPoint(x: 744, y: 226))                                // right tuft
    head.addQuadCurve(to: CGPoint(x: 776, y: 470), control: CGPoint(x: 776, y: 320))
    head.addLine(to: CGPoint(x: 776, y: 760))
    head.addLine(to: CGPoint(x: 248, y: 760))
    head.addLine(to: CGPoint(x: 248, y: 470))
    head.addQuadCurve(to: CGPoint(x: 280, y: 226), control: CGPoint(x: 248, y: 320))
    head.closeSubpath()
    ctx.addPath(head)
    ctx.setFillColor(color(0xC9D3DD))
    ctx.fillPath()
    // Face discs, eyes (amber iris, dark pupil, catch light), beak.
    disc(398, 500, 118, 0xF2F5F7)
    disc(626, 500, 118, 0xF2F5F7)
    disc(398, 500, 76, 0xFFB23E)
    disc(626, 500, 76, 0xFFB23E)
    disc(406, 508, 40, 0x1B2530)
    disc(618, 508, 40, 0x1B2530)
    disc(420, 486, 13, 0xFFFFFF)
    disc(632, 486, 13, 0xFFFFFF)
    let beak = CGMutablePath()
    beak.move(to: CGPoint(x: 478, y: 590))
    beak.addLine(to: CGPoint(x: 546, y: 590))
    beak.addLine(to: CGPoint(x: 512, y: 648))
    beak.closeSubpath()
    ctx.addPath(beak)
    ctx.setFillColor(color(0xE0891E))
    ctx.fillPath()
    // Pocket: flat top edge across the owl's chest, rounded bottom, stitched seam.
    let pocket = CGRect(x: 214, y: 640, width: 596, height: 200)
    let pocketPath = CGMutablePath()
    pocketPath.move(to: CGPoint(x: pocket.minX, y: pocket.minY))
    pocketPath.addLine(to: CGPoint(x: pocket.maxX, y: pocket.minY))
    pocketPath.addLine(to: CGPoint(x: pocket.maxX, y: pocket.maxY - 110))
    pocketPath.addQuadCurve(to: CGPoint(x: pocket.maxX - 110, y: pocket.maxY), control: CGPoint(x: pocket.maxX, y: pocket.maxY))
    pocketPath.addLine(to: CGPoint(x: pocket.minX + 110, y: pocket.maxY))
    pocketPath.addQuadCurve(to: CGPoint(x: pocket.minX, y: pocket.maxY - 110), control: CGPoint(x: pocket.minX, y: pocket.maxY))
    pocketPath.closeSubpath()
    ctx.addPath(pocketPath)
    ctx.setFillColor(color(0x3A4B5E))
    ctx.fillPath()
    ctx.setStrokeColor(color(0x6B7C8F))
    ctx.setLineWidth(10)
    ctx.setLineCap(.round)
    ctx.setLineDash(phase: 0, lengths: [26, 22])
    ctx.move(to: CGPoint(x: pocket.minX + 34, y: pocket.minY + 34))
    ctx.addLine(to: CGPoint(x: pocket.maxX - 34, y: pocket.minY + 34))
    ctx.strokePath()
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
