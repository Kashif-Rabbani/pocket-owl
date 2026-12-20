import AppKit
import SwiftUI
import XCTest
import OwlCore
@testable import PocketOwl

// Design-review harness: renders the popover and every settings pane offscreen to PNG.
// Skipped unless SNAP_DIR is set:  SNAP_DIR=/some/dir swift test --filter SnapshotTests
@MainActor
final class Snapshots: XCTestCase {
    var out: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["SNAP_DIR"] ?? "") }

    override func setUpWithError() throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["SNAP_DIR"] == nil, "set SNAP_DIR to render snapshots")
    }

    func render<V: View>(_ view: V, _ name: String, size: NSSize) {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: .darkAqua)
        win.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        for _ in 0..<10 { RunLoop.main.run(until: Date().addingTimeInterval(0.05)); host.layoutSubtreeIfNeeded() }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return XCTFail("no rep") }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent(name + ".png"))
    }

    func testPopover() {
        let v = PopoverView(target: { nil }, anchor: { nil }, dismiss: {}, openSettings: { _ in }, quit: {})
            .frame(width: 360).background(Color(nsColor: .windowBackgroundColor))
        render(v, "popover", size: NSSize(width: 360, height: 820))
    }

    func testSettingsPanes() {
        for pane in SettingsPaneID.allCases {
            let sel = SettingsSelection(); sel.pane = pane
            render(SettingsRootView(selection: sel), "settings-\(pane.rawValue)", size: NSSize(width: 760, height: 560))
        }
    }
}
