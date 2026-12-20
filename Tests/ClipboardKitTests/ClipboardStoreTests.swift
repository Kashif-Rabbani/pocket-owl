// SPDX-License-Identifier: GPL-3.0-or-later
import CryptoKit
import NookCore
import XCTest
@testable import ClipboardKit

@MainActor
final class ClipboardStoreTests: ClipboardTestCase {
    func testRoundTripThroughEncryptedIndex() throws {
        let store = try makeStore()
        store.add(.text("hello world"), sourceBundleID: "com.example.editor", sourceName: "Editor")
        store.add(.text("https://example.com"), sourceBundleID: nil, sourceName: nil)
        let png = pngData(width: 7, height: 3)
        let image = try XCTUnwrap(store.add(.image(png), sourceBundleID: nil, sourceName: nil))
        store.add(.files([URL(fileURLWithPath: "/tmp/a b.txt")]), sourceBundleID: nil, sourceName: nil)
        store.setPinned(true, id: image.id)
        store.flush()

        let reopened = try makeStore()
        XCTAssertEqual(reopened.entries, store.entries)
        XCTAssertEqual(reopened.entries.map(\.kind), [.file, .image, .link, .text])
        let img = try XCTUnwrap(reopened.entries.first { $0.kind == .image })
        XCTAssertEqual(img.pixelWidth, 7)
        XCTAssertEqual(img.pixelHeight, 3)
        XCTAssertEqual(img.title, "Image (7×3)")
        XCTAssertTrue(img.pinned)
        XCTAssertEqual(reopened.imageData(for: img), png)
        XCTAssertEqual(reopened.entries.first?.title, "a b.txt")
        let text = try XCTUnwrap(reopened.entries.last)
        XCTAssertEqual(text.sourceName, "Editor")
        XCTAssertEqual(text.charCount, 11)
    }

    func testOnDiskBytesDoNotContainPlaintext() throws {
        let secret = "correct-horse-battery-staple-4242"
        let store = try makeStore()
        store.add(.text(secret), sourceBundleID: "com.example.secretapp", sourceName: "SecretApp")
        let png = pngData(width: 16, height: 16)
        let image = try XCTUnwrap(store.add(.image(png), sourceBundleID: nil, sourceName: nil))
        store.flush()

        let index = try Data(contentsOf: store.indexURL)
        XCTAssertNil(index.range(of: Data(secret.utf8)))
        XCTAssertNil(index.range(of: Data("com.example.secretapp".utf8)))
        XCTAssertNil(index.range(of: Data("contentHash".utf8)))
        let blob = try Data(contentsOf: store.blobsDir.appendingPathComponent("\(image.blobID!.uuidString).bin"))
        XCTAssertNil(blob.range(of: png))
        XCTAssertNil(blob.range(of: Data([0x89, 0x50, 0x4E, 0x47])))

        XCTAssertEqual(try PrivateFiles.mode(of: store.directory) & 0o777, 0o700)
        XCTAssertEqual(try PrivateFiles.mode(of: store.blobsDir) & 0o777, 0o700)
        XCTAssertEqual(try PrivateFiles.mode(of: store.indexURL) & 0o777, 0o600)
    }

    func testWrongKeyIndexIsMovedAsideAndStoreStartsEmpty() throws {
        let store = try makeStore()
        store.add(.text("one"), sourceBundleID: nil, sourceName: nil)
        store.flush()
        let original = try Data(contentsOf: store.indexURL)

        let other = try ClipboardStore(directory: storeDir, secure: SecureStore(provider: StaticKeyProvider()),
                                       settings: settings)
        XCTAssertTrue(other.entries.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: other.indexURL.path))
        XCTAssertEqual(try Data(contentsOf: other.badIndexURL), original)
        other.add(.text("two"), sourceBundleID: nil, sourceName: nil)
        other.flush()
        XCTAssertEqual(try ClipboardStore(directory: storeDir, secure: SecureStore(provider: StaticKeyProvider()),
                                          settings: settings).entries.count, 0, "new store with yet another key")
    }

    func testGarbageIndexRecovers() throws {
        try PrivateFiles.ensurePrivate(storeDir)
        try Data("not sealed at all".utf8).write(to: storeDir.appendingPathComponent("index.bin"))
        let store = try makeStore()
        XCTAssertTrue(store.entries.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.badIndexURL.path))
        // Valid ciphertext of non-JSON also recovers.
        try secure.write(Data("[{\"nope\":1}]".utf8), to: store.indexURL)
        XCTAssertTrue(try makeStore().entries.isEmpty)
    }

    func testCorruptIndexKeepsBlobsAndEarlierBadIndex() throws {
        let store = try makeStore()
        let image = try XCTUnwrap(store.add(.image(pngData(width: 3, height: 3)), sourceBundleID: nil, sourceName: nil))
        store.flush()
        let blob = store.blobsDir.appendingPathComponent("\(try XCTUnwrap(image.blobID).uuidString).bin")
        try Data("garbage 1".utf8).write(to: store.indexURL)
        XCTAssertTrue(try makeStore().entries.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: blob.path), "blobs kept when the index was moved aside")

        try Data("garbage 2".utf8).write(to: store.indexURL)
        _ = try makeStore()
        XCTAssertEqual(try Data(contentsOf: store.badIndexURL), Data("garbage 1".utf8), "first bad index kept")
        XCTAssertEqual(try Data(contentsOf: storeDir.appendingPathComponent("index.bad.1")), Data("garbage 2".utf8))
    }

    func testDuplicateIsPromotedNotDuplicated() throws {
        let store = try makeStore()
        let first = try XCTUnwrap(store.add(.text("alpha"), sourceBundleID: nil, sourceName: nil))
        clock += 10
        store.add(.text("beta"), sourceBundleID: nil, sourceName: nil)
        clock += 10
        let again = try XCTUnwrap(store.add(.text("alpha"), sourceBundleID: nil, sourceName: nil))
        XCTAssertEqual(again.id, first.id)
        XCTAssertEqual(store.entries.map(\.text), ["alpha", "beta"])
        XCTAssertEqual(store.entries[0].copiedAt, clock)

        let png = pngData(width: 2, height: 2)
        let i1 = store.add(.image(png), sourceBundleID: nil, sourceName: nil)
        let i2 = store.add(.image(png), sourceBundleID: nil, sourceName: nil)
        XCTAssertEqual(i1?.id, i2?.id)
        XCTAssertEqual(store.entries.count, 3)
        let blobs = try FileManager.default.contentsOfDirectory(atPath: store.blobsDir.path)
        XCTAssertEqual(blobs.count, 1)
    }

    func testPromoteMovesToTop() throws {
        let store = try makeStore()
        let a = try XCTUnwrap(store.add(.text("a"), sourceBundleID: nil, sourceName: nil))
        store.add(.text("b"), sourceBundleID: nil, sourceName: nil)
        clock += 60
        store.promote(id: a.id)
        XCTAssertEqual(store.entries.map(\.text), ["a", "b"])
        XCTAssertEqual(store.entries[0].copiedAt, clock)
    }

    func testRetentionAndMaxItemsKeepPinned() throws {
        settings.retentionDays = 30
        settings.maxItems = 10
        let store = try makeStore()
        let old = try XCTUnwrap(store.add(.text("old pinned"), sourceBundleID: nil, sourceName: nil))
        store.setPinned(true, id: old.id)
        store.add(.text("old unpinned"), sourceBundleID: nil, sourceName: nil)
        clock += 31 * 86_400
        store.add(.text("fresh"), sourceBundleID: nil, sourceName: nil)
        XCTAssertEqual(Set(store.entries.compactMap(\.text)), ["old pinned", "fresh"])

        for i in 0..<15 {
            clock += 1
            store.add(.text("item \(i)"), sourceBundleID: nil, sourceName: nil)
        }
        XCTAssertEqual(store.entries.count, 10)
        XCTAssertTrue(store.entries.contains { $0.id == old.id && $0.pinned })
        XCTAssertEqual(store.entries.first?.text, "item 14")
        XCTAssertFalse(store.entries.contains { $0.text == "item 5" })
        XCTAssertTrue(store.entries.contains { $0.text == "item 6" })
    }

    func testRetentionAppliedOnLoad() throws {
        let store = try makeStore()
        store.add(.text("ancient"), sourceBundleID: nil, sourceName: nil)
        store.flush()
        clock += 40 * 86_400
        XCTAssertTrue(try makeStore().entries.isEmpty)
    }

    func testTrimDeletesBlobFiles() throws {
        settings.maxItems = 10
        let store = try makeStore()
        let img = try XCTUnwrap(store.add(.image(pngData(width: 1, height: 1)), sourceBundleID: nil, sourceName: nil))
        for i in 0..<10 { store.add(.text("t\(i)"), sourceBundleID: nil, sourceName: nil) }
        XCTAssertNil(store.entry(id: img.id))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.blobsDir.path), [])
    }

    func testOrphanBlobsRemovedOnLoad() throws {
        let store = try makeStore()
        let img = try XCTUnwrap(store.add(.image(pngData(width: 1, height: 1)), sourceBundleID: nil, sourceName: nil))
        store.flush()
        let orphan = store.blobsDir.appendingPathComponent("\(UUID().uuidString).bin")
        try Data([1, 2, 3]).write(to: orphan)
        _ = try makeStore()
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path))
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: store.blobsDir.appendingPathComponent("\(img.blobID!.uuidString).bin").path))
    }

    func testDeleteAndDeleteAll() throws {
        let store = try makeStore()
        let a = try XCTUnwrap(store.add(.text("a"), sourceBundleID: nil, sourceName: nil))
        let b = try XCTUnwrap(store.add(.text("b"), sourceBundleID: nil, sourceName: nil))
        let c = try XCTUnwrap(store.add(.text("c"), sourceBundleID: nil, sourceName: nil))
        let img = try XCTUnwrap(store.add(.image(pngData(width: 1, height: 1)), sourceBundleID: nil, sourceName: nil))
        store.setPinned(true, id: c.id)

        store.delete(ids: [a.id])
        XCTAssertNil(store.entry(id: a.id))
        XCTAssertEqual(store.entries.count, 3)

        store.deleteAll(keepPinned: true)
        XCTAssertEqual(store.entries.map(\.id), [c.id])
        XCTAssertNil(store.entry(id: b.id))
        XCTAssertNil(store.entry(id: img.id))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.blobsDir.path), [])

        store.deleteAll(keepPinned: false)
        XCTAssertTrue(store.entries.isEmpty)
        store.flush()
        XCTAssertTrue(try makeStore().entries.isEmpty)
    }

    func testUpdateTextRedetectsKind() throws {
        let store = try makeStore()
        let e = try XCTUnwrap(store.add(.text("draft"), sourceBundleID: nil, sourceName: nil))
        store.updateText(id: e.id, text: "https://example.com/x")
        let updated = try XCTUnwrap(store.entry(id: e.id))
        XCTAssertEqual(updated.kind, .link)
        XCTAssertEqual(updated.charCount, 21)
        XCTAssertNotEqual(updated.contentHash, e.contentHash)
        // Images and files have no text to edit.
        let img = try XCTUnwrap(store.add(.image(pngData(width: 1, height: 1)), sourceBundleID: nil, sourceName: nil))
        store.updateText(id: img.id, text: "x")
        XCTAssertEqual(store.entry(id: img.id)?.kind, .image)
        XCTAssertNil(store.entry(id: img.id)?.text)
    }

    func testFilteredGroupsByDayWithPinnedFirst() throws {
        let store = try makeStore()
        // clock = Friday 2027-01-15 08:00 UTC
        store.add(.text("two weeks ago"), sourceBundleID: nil, sourceName: nil)
        clock += 11 * 86_400
        store.add(.text("three days ago"), sourceBundleID: nil, sourceName: nil)
        clock += 2 * 86_400
        let pinned = try XCTUnwrap(store.add(.text("yesterday pinned"), sourceBundleID: nil, sourceName: nil))
        store.setPinned(true, id: pinned.id)
        store.add(.text("yesterday https://example.com"), sourceBundleID: nil, sourceName: "Browser")
        clock += 86_400
        store.add(.text("#ff0000"), sourceBundleID: nil, sourceName: nil)
        store.add(.text("today text"), sourceBundleID: nil, sourceName: nil)

        let groups = store.filtered(query: "", kind: nil)
        XCTAssertEqual(groups.map(\.day), ["Pinned", "Today", "Yesterday", "Tuesday", "15 January"])
        XCTAssertEqual(groups[0].items.map(\.text), ["yesterday pinned"])
        XCTAssertEqual(groups[1].items.map(\.text), ["today text", "#ff0000"])

        XCTAssertEqual(store.filtered(query: "", kind: .color).flatMap(\.items).map(\.text), ["#ff0000"])
        XCTAssertEqual(store.filtered(query: "BROWSER", kind: nil).flatMap(\.items).count, 1)
        XCTAssertEqual(store.filtered(query: "example", kind: .text).flatMap(\.items).count, 1)
        XCTAssertTrue(store.filtered(query: "zzz", kind: nil).isEmpty)
    }

    func testGroupMergesOutOfOrderTimestampsIntoOneGroupPerDay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC
        // Newest-first list, but the clock was set back once: Today, Yesterday, Today again.
        let items = [
            ClipEntry(kind: .text, text: "a", copiedAt: now.addingTimeInterval(-60)),
            ClipEntry(kind: .text, text: "b", copiedAt: now.addingTimeInterval(-86_400)),
            ClipEntry(kind: .text, text: "c", copiedAt: now.addingTimeInterval(-120)),
        ]
        let groups = ClipboardStore.group(items, now: now, calendar: calendar)
        XCTAssertEqual(groups.map(\.day), ["Today", "Yesterday"])
        XCTAssertEqual(groups[0].items.map(\.text), ["a", "c"])
        XCTAssertEqual(groups[1].items.map(\.text), ["b"])
    }

    func testTitleOfHugeTextIsFirstLineCappedAt200() {
        let huge = ClipEntry(kind: .text, text: "\n  first line  \nsecond" + String(repeating: "x", count: 900_000))
        XCTAssertEqual(huge.title, "first line")
        let oneLine = ClipEntry(kind: .text, text: String(repeating: "y", count: 900_000))
        XCTAssertEqual(oneLine.title.count, 200)
        XCTAssertTrue(huge.matches("SECOND"), "search still covers the full text")
        XCTAssertTrue(ClipEntry(kind: .image, pixelWidth: 2, pixelHeight: 2).matches("image"), "non-text entries match on title")
    }

    func testDayLabelAcrossYears() {
        let now = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15
        let lastYear = now.addingTimeInterval(-40 * 86_400)
        XCTAssertEqual(ClipboardStore.dayLabel(lastYear, now: now, calendar: calendar), "6 December 2026")
        XCTAssertEqual(ClipboardStore.dayLabel(now.addingTimeInterval(-60), now: now, calendar: calendar), "Today")
    }
}

private struct FailingKeyProvider: KeyProvider {
    func key() throws -> SymmetricKey { throw KeychainKeyError.keychain(-25293) }
}

@MainActor
final class ClipboardStoreKeyFailureTests: ClipboardTestCase {
    func testUnavailableKeyThrowsAndKeepsIndex() throws {
        let store = try makeStore()
        store.add(.text("keep me"), sourceBundleID: nil, sourceName: nil)
        store.flush()
        XCTAssertThrowsError(try ClipboardStore(directory: storeDir, secure: SecureStore(provider: FailingKeyProvider()),
                                                settings: settings))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.badIndexURL.path))
        XCTAssertEqual(try makeStore().entries.first?.text, "keep me")
    }
}
