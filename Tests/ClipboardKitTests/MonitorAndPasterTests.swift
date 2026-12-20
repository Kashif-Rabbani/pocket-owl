// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import XCTest
@testable import ClipboardKit

/// Uses a uniquely named private pasteboard, never `NSPasteboard.general`.
@MainActor
final class MonitorAndPasterTests: ClipboardTestCase {
    var pasteboard: NSPasteboard!
    var source: (bundleID: String?, name: String?) = ("com.example.editor", "Editor")

    override func setUp() async throws {
        try await super.setUp()
        pasteboard = NSPasteboard(name: NSPasteboard.Name("io.github.kashif-rabbani.PocketOwl.test.\(UUID().uuidString)"))
        Paster.pasteboard = pasteboard
        Paster.settings = settings
    }

    override func tearDown() async throws {
        pasteboard.releaseGlobally()
        Paster.pasteboard = .general
        Paster.settings = ClipboardSettings()
        Paster.store = nil
        try await super.tearDown()
    }

    func makeMonitor(_ store: ClipboardStore) -> ClipboardMonitor {
        ClipboardMonitor(store: store, settings: settings, pasteboard: pasteboard) { [unowned self] in self.source }
    }

    func put(_ string: String, extraTypes: [String] = []) {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString(string, forType: .string)
        for t in extraTypes { item.setData(Data(), forType: NSPasteboard.PasteboardType(t)) }
        pasteboard.writeObjects([item])
    }

    func testMonitorRecordsTextAndSkipsUnchanged() throws {
        let store = try makeStore()
        let monitor = makeMonitor(store)
        XCTAssertNil(monitor.poll())
        put("hello")
        XCTAssertEqual(monitor.poll(), .record)
        XCTAssertNil(monitor.poll())
        XCTAssertEqual(store.entries.first?.text, "hello")
        XCTAssertEqual(store.entries.first?.sourceBundleID, "com.example.editor")
    }

    func testMonitorSkipsConcealedAndDisabledApps() throws {
        let store = try makeStore()
        let monitor = makeMonitor(store)
        put("p4ssw0rd", extraTypes: ["org.nspasteboard.ConcealedType"])
        XCTAssertEqual(monitor.poll(), .skipSensitive)
        source = ("com.apple.Passwords", "Passwords")
        put("from passwords")
        XCTAssertEqual(monitor.poll(), .skipDisabledApp)
        source = ("com.apple.keychainaccess", "Keychain Access")
        put("from keychain")
        XCTAssertEqual(monitor.poll(), .skipDisabledApp)
        XCTAssertTrue(store.entries.isEmpty)

        settings.disabledApps = []
        put("now allowed")
        XCTAssertEqual(monitor.poll(), .record)
    }

    func testMonitorSkipsCopyFromDisabledAppAfterQuickAppSwitch() throws {
        let store = try makeStore()
        source = ("com.apple.Passwords", "Passwords")
        let monitor = makeMonitor(store)
        XCTAssertNil(monitor.poll(), "Passwords frontmost at a no-change poll")
        put("secret")
        source = ("com.example.editor", "Editor") // Cmd-Tab within 0.5 s
        XCTAssertEqual(monitor.poll(), .skipDisabledApp)

        // Activation notification between polls also counts.
        monitor.noteActivated("com.apple.keychainaccess")
        put("secret2")
        XCTAssertEqual(monitor.poll(), .skipDisabledApp)
        XCTAssertTrue(store.entries.isEmpty)

        put("fine")
        XCTAssertEqual(monitor.poll(), .record, "seen set resets after each processed change")
        XCTAssertEqual(store.entries.map(\.text), ["fine"])
    }

    func testPolicySourcePrefersDisabledSeenApp() {
        let disabled: Set<String> = ["com.apple.Passwords"]
        XCTAssertEqual(ClipboardMonitor.policySource(current: "a", seenSinceLastChange: ["a", "com.apple.Passwords"],
                                                     disabledApps: disabled), "com.apple.Passwords")
        XCTAssertEqual(ClipboardMonitor.policySource(current: "a", seenSinceLastChange: ["b"], disabledApps: disabled), "a")
        XCTAssertNil(ClipboardMonitor.policySource(current: nil, seenSinceLastChange: [], disabledApps: disabled))
    }

    func testMonitorDiscardsContentChangedDuringRead() throws {
        let store = try makeStore()
        let monitor = makeMonitor(store)
        put("first")
        monitor.afterRead = { [unowned self] in
            self.put("swapped", extraTypes: ["org.nspasteboard.ConcealedType"])
        }
        XCTAssertNil(monitor.poll(), "changeCount moved during the read: discard")
        monitor.afterRead = nil
        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertEqual(monitor.poll(), .skipSensitive, "next poll handles the new change")
        XCTAssertTrue(store.entries.isEmpty)
    }

    func testMonitorReadsFilesAndImages() throws {
        let store = try makeStore()
        let monitor = makeMonitor(store)
        pasteboard.clearContents()
        pasteboard.writeObjects([URL(fileURLWithPath: "/tmp/one.txt") as NSURL, URL(fileURLWithPath: "/tmp/two.txt") as NSURL])
        XCTAssertEqual(monitor.poll(), .record)
        XCTAssertEqual(store.entries.first?.kind, .file)
        XCTAssertEqual(store.entries.first?.files.map(\.path), ["/tmp/one.txt", "/tmp/two.txt"])
        XCTAssertEqual(store.entries.first?.title, "2 Files")

        let tiff = try XCTUnwrap(NSBitmapImageRep(data: pngData(width: 5, height: 4))?.tiffRepresentation)
        pasteboard.clearContents()
        pasteboard.setData(tiff, forType: .tiff)
        XCTAssertEqual(monitor.poll(), .record)
        let img = try XCTUnwrap(store.entries.first)
        XCTAssertEqual(img.kind, .image)
        XCTAssertEqual(img.title, "Image (5×4)")
        XCTAssertTrue(Paster.isPNG(try XCTUnwrap(store.imageData(for: img))), "TIFF stored as PNG")
    }

    func testPasterCopyWritesMarkerAndMonitorIgnoresIt() throws {
        let store = try makeStore()
        Paster.store = store
        let monitor = makeMonitor(store)
        let a = try XCTUnwrap(store.add(.text("first"), sourceBundleID: nil, sourceName: nil))
        store.add(.text("second"), sourceBundleID: nil, sourceName: nil)

        Paster.copy(a)
        XCTAssertEqual(pasteboard.string(forType: .string), "first")
        XCTAssertTrue(pasteboard.types?.contains(NSPasteboard.PasteboardType(CapturePolicy.selfWriteType)) ?? false)
        XCTAssertEqual(store.entries.first?.id, a.id, "update history after action promotes")
        XCTAssertEqual(monitor.poll(), .skipSelfWrite)
        XCTAssertEqual(store.entries.count, 2)

        settings.updateHistoryAfterAction = false
        let second = try XCTUnwrap(store.entries.last)
        Paster.copy(second)
        XCTAssertEqual(store.entries.first?.id, a.id, "no promotion when the setting is off")
    }

    func testPasterCopiesImageAndFiles() throws {
        let store = try makeStore()
        Paster.store = store
        let png = pngData(width: 3, height: 3)
        let img = try XCTUnwrap(store.add(.image(png), sourceBundleID: nil, sourceName: nil))
        Paster.copy(img)
        XCTAssertEqual(pasteboard.data(forType: .png), png)

        let urls = [URL(fileURLWithPath: "/tmp/x.txt"), URL(fileURLWithPath: "/tmp/y.txt")]
        let files = try XCTUnwrap(store.add(.files(urls), sourceBundleID: nil, sourceName: nil))
        Paster.copy(files)
        let read = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        XCTAssertEqual(read?.map(\.path), urls.map(\.path))
    }

    func testPasteRefusesInvalidTargets() throws {
        let store = try makeStore()
        Paster.store = store
        let e = try XCTUnwrap(store.add(.text("x"), sourceBundleID: nil, sourceName: nil))
        XCTAssertFalse(Paster.paste(e, into: nil))
        XCTAssertFalse(Paster.isValidTarget(NSRunningApplication.current), "never paste into Pocket Owl itself")
        XCTAssertEqual(pasteboard.string(forType: .string), "x", "still copied")
    }
}
