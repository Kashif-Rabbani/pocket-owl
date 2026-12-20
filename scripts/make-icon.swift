// SPDX-License-Identifier: GPL-3.0-or-later
// Draws the Nook app icon ("living boxes": RAM bar, Keep Awake moon, clipboard) and writes the AppIcon.appiconset PNGs + Contents.json.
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
    // "Living boxes": each tile is a feature.
    // Tall tile: RAM bar, track plus a fill about 63% full.
    box(CGRect(x: 276, y: 276, width: 216, height: 472), 0x3A4B5E)
    box(CGRect(x: 276, y: 452, width: 216, height: 296), 0xF2F5F7)
    // Top-right tile: Keep Awake moon, a crescent carved by an offset disc.
    box(CGRect(x: 532, y: 276, width: 216, height: 216), 0x808991)
    ctx.setFillColor(color(0x1B2530))
    ctx.fillEllipse(in: CGRect(x: 572, y: 316, width: 136, height: 136))
    ctx.setFillColor(color(0x808991))
    ctx.fillEllipse(in: CGRect(x: 612, y: 296, width: 124, height: 124))
    // Bottom-right tile: clipboard, two text lines.
    box(CGRect(x: 532, y: 532, width: 216, height: 216), 0xFFB23E)
    box(CGRect(x: 580, y: 600, width: 120, height: 26), 0x633806, radius: 13)
    box(CGRect(x: 580, y: 654, width: 80, height: 26), 0x633806, radius: 13)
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
