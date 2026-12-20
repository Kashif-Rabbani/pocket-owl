// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
import NookCore
@testable import StorageKit

final class TrashGuardTests: XCTestCase {
    var home: TempTree!
    var outside: TempTree!

    override func setUpWithError() throws {
        home = try TempTree()
        outside = try TempTree()
        try home.file("Library/Caches/com.app/blob", bytes: 100)
        try home.file("proj/node_modules/x.js", bytes: 100)
        try home.file("proj/notes.txt", bytes: 100)
        try outside.file("victim/data.txt", bytes: 100)
        try FileManager.default.createSymbolicLink(at: home.root.appendingPathComponent("evil"),
                                                   withDestinationURL: outside.root.appendingPathComponent("victim"))
        // A real folder reached through a symlinked parent.
        try FileManager.default.createSymbolicLink(at: home.root.appendingPathComponent("linkdir"),
                                                   withDestinationURL: outside.root)
        for p in TrashGuard.protectedPaths where !p.isEmpty { try home.dir(p) }
    }

    override func tearDown() {
        home.cleanup()
        outside.cleanup()
    }

    func testTable() {
        let allowed: Set<String> = [
            "Library/Caches/com.app", "proj/node_modules", "evil", "linkdir/victim", "gone",
            "Library", "Downloads", "Library/Containers", ".Trash", ".Trash/old",
            "Library/Messages/Attachments", "Library/Mail/V10", "Library/Keychains/x",
            "Library/Preferences/com.app.plist", "Library/Mobile Documents/com~apple~CloudDocs",
            "Library/Group Containers/group.app",
        ]
        let h = home.root
        let cases: [(String, URL, TrashGuard.Rejection?)] = [
            ("valid cache", h.appendingPathComponent("Library/Caches/com.app"), nil),
            ("valid node_modules", h.appendingPathComponent("proj/node_modules"), nil),
            ("home itself", h, .protected),
            ("home with trailing slash", URL(fileURLWithPath: h.path + "/"), .protected),
            ("Library", h.appendingPathComponent("Library"), .protected),
            ("Downloads", h.appendingPathComponent("Downloads"), .protected),
            ("Library/Containers", h.appendingPathComponent("Library/Containers"), .protected),
            ("outside home", outside.root.appendingPathComponent("victim"), .outsideHome),
            ("dot-dot out of home", h.appendingPathComponent("proj/../../escape"), .outsideHome),
            ("dot-dot onto protected", h.appendingPathComponent("proj/../Library"), .protected),
            ("dot-dot onto valid", h.appendingPathComponent("proj/../proj/node_modules"), nil),
            ("not in scan", h.appendingPathComponent("proj/notes.txt"), .notInScan),
            ("symlink item", h.appendingPathComponent("evil"), .symlink),
            ("symlinked parent", h.appendingPathComponent("linkdir/victim"), .outsideHome),
            ("missing", h.appendingPathComponent("gone"), .missing),
            ("Trash", h.appendingPathComponent(".Trash"), .protected),
            ("inside Trash", h.appendingPathComponent(".Trash/old"), .protected),
            ("Messages child", h.appendingPathComponent("Library/Messages/Attachments"), .protected),
            ("Mail child", h.appendingPathComponent("Library/Mail/V10"), .protected),
            ("Keychains child", h.appendingPathComponent("Library/Keychains/x"), .protected),
            ("Preferences child", h.appendingPathComponent("Library/Preferences/com.app.plist"), .protected),
            ("iCloud child", h.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs"), .protected),
            ("Group Containers child", h.appendingPathComponent("Library/Group Containers/group.app"), .protected),
        ]
        for (name, url, expected) in cases {
            XCTAssertEqual(TrashGuard.check(url, home: h, allowed: allowed), expected, name)
        }
    }

    func testEveryProtectedPathFromThePlanIsBlocked() {
        let plan = ["Library", "Documents", "Desktop", "Downloads", "Pictures", "Music", "Movies",
                    "Library/Application Support", "Library/Preferences", "Library/Keychains", "Library/Mail",
                    "Library/Messages", "Library/Containers", "Library/Group Containers", "Library/Mobile Documents"]
        for p in plan {
            XCTAssertEqual(TrashGuard.check(home.root.appendingPathComponent(p), home: home.root, allowed: Set(plan)),
                           .protected, p)
        }
    }

    // MARK: Trasher (trash + confirm injected; nothing touches the real Trash)

    private func result() -> ScanResult {
        ScanResult(home: home.root,
                   safe: [Finding(path: "Library/Caches/com.app", title: "App cache", bytes: 100, explanation: "")],
                   yourCall: [Finding(path: "proj/node_modules", title: "node_modules", bytes: 100, explanation: ""),
                              Finding(path: "evil", title: "evil", bytes: 1, explanation: "")],
                   biggest: [Finding(path: "Downloads", title: "Downloads", bytes: 1, explanation: "")],
                   unreadable: 0, totalBytes: 300)
    }

    @MainActor
    func testTrasherOnlyTrashesValidatedItemsAfterConfirm() {
        let r = result()
        var trashed: [URL] = []
        var prompt = ""
        var t = Trasher()
        t.confirm = { title, detail in prompt = title + detail; return true }
        t.trash = { trashed.append($0) }
        let stranger = Finding(path: "proj/notes.txt", title: "x", bytes: 1, explanation: "")
        let out = t.run(r.safe + r.yourCall + r.biggest + [stranger], in: r)

        XCTAssertEqual(out.trashed, ["Library/Caches/com.app", "proj/node_modules"])
        XCTAssertEqual(trashed.map(\.lastPathComponent), ["com.app", "node_modules"])
        XCTAssertEqual(out.rejected, ["evil": .symlink, "Downloads": .protected, "proj/notes.txt": .notInScan])
        XCTAssertTrue(prompt.contains("~/proj/node_modules"))
        XCTAssertTrue(prompt.contains("Move 2 items"))
    }

    @MainActor
    func testTrasherConfirmShowsFullSizeAndSkipsNestedSelection() {
        let project = Finding(path: "proj", title: "Large project", bytes: 2_000_000_000,
                              explanation: "", trashBytes: 12_000_000_000)
        let nested = Finding(path: "proj/node_modules", title: "node_modules", bytes: 10_000_000_000, explanation: "")
        let r = ScanResult(home: home.root, safe: [], yourCall: [project, nested], biggest: [],
                           unreadable: 0, totalBytes: 12_000_000_000)
        var title = ""
        var trashed: [String] = []
        var t = Trasher()
        t.confirm = { tt, _ in title = tt; return true }
        t.trash = { trashed.append($0.lastPathComponent) }
        let out = t.run([nested, project], in: r)

        XCTAssertEqual(title, "Move 1 item (\(Bytes.format(12_000_000_000))) to the Trash?")
        XCTAssertEqual(trashed, ["proj"])
        XCTAssertEqual(out.trashed, ["proj"])
    }

    @MainActor
    func testTrasherDoesNothingWhenCancelled() {
        let r = result()
        var trashCalls = 0
        var t = Trasher()
        t.confirm = { _, _ in false }
        t.trash = { _ in trashCalls += 1 }
        let out = t.run(r.safe, in: r)
        XCTAssertTrue(out.cancelled)
        XCTAssertEqual(trashCalls, 0)
        XCTAssertTrue(out.trashed.isEmpty)
    }

    @MainActor
    func testTrasherSkipsConfirmWhenNothingIsValid() {
        let r = result()
        var asked = false
        var t = Trasher()
        t.confirm = { _, _ in asked = true; return true }
        t.trash = { _ in XCTFail("must not trash") }
        let out = t.run(r.biggest, in: r)
        XCTAssertFalse(asked)
        XCTAssertEqual(out.rejected, ["Downloads": .protected])
    }

    @MainActor
    func testTrasherRechecksAfterConfirm() throws {
        let r = result()
        var t = Trasher()
        // The folder disappears while the dialog is open.
        t.confirm = { [home] _, _ in
            try? FileManager.default.removeItem(at: home!.root.appendingPathComponent("proj/node_modules"))
            return true
        }
        t.trash = { _ in }
        let out = t.run(r.yourCall, in: r)
        XCTAssertEqual(out.rejected["proj/node_modules"], .missing)
        XCTAssertTrue(out.trashed.isEmpty)
    }

    @MainActor
    func testTrashFailureIsReported() {
        let r = result()
        var t = Trasher()
        t.confirm = { _, _ in true }
        t.trash = { _ in throw CocoaError(.fileWriteNoPermission) }
        let out = t.run(r.safe, in: r)
        XCTAssertEqual(out.failed, ["Library/Caches/com.app"])
    }
}
