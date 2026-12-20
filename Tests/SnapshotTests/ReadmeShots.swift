import AppKit
import CryptoKit
import SwiftUI
import XCTest
import OwlCore
@testable import ClipboardKit
@testable import PocketOwl

// README images with demo data only (never the real history):  SNAP_DIR=/some/dir swift test --filter ReadmeShots
@MainActor
final class ReadmeShots: XCTestCase {
    var out: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["SNAP_DIR"] ?? "") }
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("pocketowl-readme-\(UUID().uuidString)")

    override func setUpWithError() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SNAP_DIR"] == nil, "set SNAP_DIR to render README images")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    /// Renders in an on-screen (but off-display) window so lists and materials draw as in the app.
    func render<V: View>(_ view: V, _ name: String, size: NSSize) {
        let host = NSHostingView(rootView: view)
        let win = NSWindow(contentRect: NSRect(origin: NSPoint(x: -5000, y: -5000), size: size),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: .darkAqua)
        win.contentView = host
        win.orderFrontRegardless()
        for _ in 0..<20 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)); host.layoutSubtreeIfNeeded() }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return XCTFail("no rep") }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name + ".png"))
        win.orderOut(nil)
    }

    func demoImage(_ w: Int, _ h: Int, _ hue: CGFloat) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGradient(starting: NSColor(hue: hue, saturation: 0.6, brightness: 0.9, alpha: 1),
                   ending: NSColor(hue: hue + 0.15, saturation: 0.7, brightness: 0.5, alpha: 1))!
            .draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: 60)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    func testClipboardPanel() throws {
        let suite = "pocketowl.readme.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = ClipboardSettings(settings: Settings(defaults: defaults))
        var clock = Date().addingTimeInterval(-3600)
        let store = try ClipboardStore(directory: tempDir.appendingPathComponent("Clipboard"),
                                       secure: SecureStore(provider: StaticKeyProvider(key: SymmetricKey(size: .bits256))),
                                       settings: settings) { clock }
        let demo: [(CaptureContent, String, String)] = [
            (.text("scripts/build.sh --install"), "com.apple.Terminal", "Terminal"),
            (.image(demoImage(1280, 800, 0.08)), "com.apple.Preview", "Preview"),
            (.text("#F5A623"), "com.apple.TextEdit", "TextEdit"),
            (.text("Meeting notes: ship v0.2 on Friday, then update the README screenshots."), "com.apple.Notes", "Notes"),
            (.image(demoImage(900, 1200, 0.55)), "com.apple.Preview", "Preview"),
            (.text("let total = items.reduce(0) { $0 + $1.price }"), "com.apple.dt.Xcode", "Xcode"),
            (.text("https://developer.apple.com/documentation/appkit"), "com.apple.Safari", "Safari"),
            (.text("https://github.com/Kashif-Rabbani/pocket-owl"), "com.apple.Safari", "Safari"),
        ]
        for (content, app, name) in demo {
            clock += 300
            store.add(content, sourceBundleID: app, sourceName: name)
        }
        let model = PanelModel(store: store)
        model.reset(target: NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
        render(PanelView(model: model).frame(width: 760, height: 480).background(Color(white: 0.11)),
               "clipboard-panel", size: NSSize(width: 760, height: 480))

        model.selectAll()
        model.marked.subtract(store.entries.suffix(5).map(\.id))
        render(PanelView(model: model).frame(width: 760, height: 480).background(Color(white: 0.11)),
               "clipboard-multiselect", size: NSSize(width: 760, height: 480))
    }
}
