// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox
import XCTest
@testable import ClipboardKit

@MainActor
final class ClipActionTests: XCTestCase {
    func testShortcutTableMatchesPlan() {
        let expected: [ClipAction: [String]] = [
            .paste: ["↵"], .copy: ["⌘", "↵"], .pasteKeepOpen: ["⌥", "↵"], .openInBrowser: ["⌘", "O"],
            .share: ["⇧", "⌘", "E"], .edit: ["⌘", "E"], .pin: ["⇧", "⌘", "P"], .delete: ["⌃", "X"],
            .deleteEntries: ["⇧", "⌘", "X"], .deleteAll: ["⌃", "⇧", "X"],
        ]
        XCTAssertEqual(Set(ClipAction.allCases), Set(expected.keys))
        for action in ClipAction.allCases {
            XCTAssertEqual(action.keyGlyphs, expected[action], action.rawValue)
            XCTAssertEqual(ClipAction.matching(keyCode: action.keyCode, modifiers: action.modifiers), action)
        }
        // Shortcuts are unique and caps lock / fn do not break matching.
        XCTAssertEqual(Set(ClipAction.allCases.map { "\($0.keyCode)-\($0.modifiers.rawValue)" }).count, ClipAction.allCases.count)
        XCTAssertEqual(ClipAction.matching(keyCode: kVK_ANSI_X, modifiers: [.control, .capsLock]), .delete)
        XCTAssertEqual(ClipAction.matching(keyCode: kVK_ANSI_KeypadEnter, modifiers: []), .paste)
        XCTAssertNil(ClipAction.matching(keyCode: kVK_ANSI_X, modifiers: []), "plain X types into the filter")
        XCTAssertTrue(ClipAction.deleteAll.isDestructive)
        XCTAssertFalse(ClipAction.copy.isDestructive)
    }

    func testAvailability() {
        let link = ClipEntry(kind: .link, text: "https://example.com")
        let mail = ClipEntry(kind: .link, text: "mailto:a@example.com")
        let image = ClipEntry(kind: .image)
        XCTAssertTrue(ClipAction.available(for: link).contains(.openInBrowser))
        XCTAssertFalse(ClipAction.available(for: mail).contains(.openInBrowser))
        XCTAssertFalse(ClipAction.available(for: image).contains(.openInBrowser))
        XCTAssertFalse(ClipAction.available(for: image).contains(.edit))
        XCTAssertTrue(ClipAction.available(for: link).contains(.edit))
        XCTAssertEqual(ClipAction.available(for: nil), [.deleteEntries, .deleteAll])
        XCTAssertEqual(ClipAction.pin.title(for: ClipEntry(kind: .text, text: "x", pinned: true), appName: "X"), "Unpin Entry")
        XCTAssertEqual(ClipAction.paste.title(for: link, appName: "Safari"), "Paste to Safari")
    }

    func testDeleteRangeExcludesPinnedAndOlder() {
        let now = Date(timeIntervalSince1970: 10_000)
        let recent = ClipEntry(kind: .text, text: "a", copiedAt: now.addingTimeInterval(-100))
        let pinned = ClipEntry(kind: .text, text: "b", copiedAt: now.addingTimeInterval(-100), pinned: true)
        let old = ClipEntry(kind: .text, text: "c", copiedAt: now.addingTimeInterval(-4000))
        XCTAssertEqual(DeleteRange.fiveMinutes.ids(in: [recent, pinned, old], now: now), [recent.id])
        XCTAssertEqual(DeleteRange.day.ids(in: [recent, pinned, old], now: now), [recent.id, old.id])
    }

    func testTypeFilterOrderAndKinds() {
        XCTAssertEqual(TypeFilter.allCases.map(\.title),
                       ["All Types", "Text Only", "Images Only", "Files Only", "Links Only", "Colors Only"])
        XCTAssertNil(TypeFilter.all.kind)
        XCTAssertEqual(TypeFilter.link.kind, .link)
    }
}

@MainActor
final class PanelModelTests: ClipboardTestCase {
    var pasteboard: NSPasteboard!
    var closes = 0
    var confirmAnswer = false
    var confirmations: [String] = []
    var opened: [URL] = []
    var shared: [[Any]] = []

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

    func makeModel() throws -> (PanelModel, ClipboardStore) {
        let store = try makeStore()
        Paster.store = store
        let model = PanelModel(store: store)
        model.close = { [unowned self] in self.closes += 1 }
        model.confirm = { [unowned self] title, _, _ in self.confirmations.append(title); return self.confirmAnswer }
        model.openURL = { [unowned self] in self.opened.append($0) }
        model.share = { [unowned self] in self.shared.append($0) }
        model.now = { [unowned self] in self.clock }
        return (model, store)
    }

    @discardableResult
    func key(_ model: PanelModel, _ code: Int, _ mods: NSEvent.ModifierFlags = []) -> Bool {
        model.handleKey(keyCode: code, modifiers: mods)
    }

    func seed(_ store: ClipboardStore, _ texts: [String]) {
        for t in texts {
            clock += 1
            store.add(.text(t), sourceBundleID: nil, sourceName: nil)
        }
    }

    func testArrowNavigationAndFilter() throws {
        let (model, store) = try makeModel()
        seed(store, ["alpha", "beta", "gamma"])
        XCTAssertEqual(model.selected?.text, "gamma")
        XCTAssertTrue(key(model, kVK_DownArrow))
        XCTAssertEqual(model.selected?.text, "beta")
        key(model, kVK_DownArrow); key(model, kVK_DownArrow)
        XCTAssertEqual(model.selected?.text, "alpha", "clamped at the end")
        key(model, kVK_UpArrow)
        XCTAssertEqual(model.selected?.text, "beta")
        model.query = "alp"
        XCTAssertEqual(model.flat.map(\.text), ["alpha"])
        XCTAssertEqual(model.selected?.text, "alpha")
        XCTAssertFalse(key(model, kVK_ANSI_A), "letters go to the filter field")
    }

    func testGroupsCacheRefreshesOnStoreAndTypeFilterChanges() throws {
        let (model, store) = try makeModel()
        seed(store, ["alpha"])
        XCTAssertEqual(model.flat.map(\.text), ["alpha"])
        seed(store, ["https://example.com"])
        XCTAssertEqual(model.flat.map(\.text), ["https://example.com", "alpha"], "store change clears the cache")
        model.typeFilter = .link
        XCTAssertEqual(model.flat.map(\.text), ["https://example.com"])
        store.delete(ids: Set(store.entries.map(\.id)))
        XCTAssertTrue(model.groups.isEmpty)
    }

    func testEscapeClearsQueryThenCloses() throws {
        let (model, _) = try makeModel()
        model.query = "x"
        key(model, kVK_Escape)
        XCTAssertEqual(model.query, "")
        XCTAssertEqual(closes, 0)
        key(model, kVK_Escape)
        XCTAssertEqual(closes, 1)
    }

    func testCopyShortcutCopiesAndCloses() throws {
        let (model, store) = try makeModel()
        seed(store, ["one", "two"])
        key(model, kVK_DownArrow)
        XCTAssertTrue(key(model, kVK_Return, .command))
        XCTAssertEqual(pasteboard.string(forType: .string), "one")
        XCTAssertEqual(closes, 1)
        XCTAssertEqual(store.entries.first?.text, "one", "promoted after action")
    }

    func testPasteWithoutTargetCopiesAndCloses() throws {
        let (model, store) = try makeModel()
        seed(store, ["only"])
        model.reset(target: nil)
        key(model, kVK_Return)
        XCTAssertEqual(closes, 1)
        XCTAssertEqual(pasteboard.string(forType: .string), "only")
        XCTAssertEqual(model.appName, "Active App")
    }

    func testPasteMovesTheEntryToTheTop() throws {
        let (model, store) = try makeModel()
        seed(store, ["old", "new"])
        model.reset(target: nil)
        key(model, kVK_DownArrow)                 // select "old"
        key(model, kVK_Return)
        XCTAssertEqual(store.entries.map(\.text), ["old", "new"], "pasted entry is now first")
        XCTAssertEqual(model.flat.first?.text, "old", "and first in the list")
    }

    func testPastingAnImageMovesItToTheTop() throws {
        let (model, store) = try makeModel()
        clock += 1
        store.add(.image(pngData(width: 4, height: 4)), sourceBundleID: nil, sourceName: nil)
        seed(store, ["newer text"])
        model.reset(target: nil)
        key(model, kVK_DownArrow)                 // select the image
        XCTAssertEqual(model.selected?.kind, .image)
        key(model, kVK_Return)
        XCTAssertEqual(store.entries.first?.kind, .image)
        XCTAssertEqual(model.flat.first?.kind, .image)
    }

    func testActionsMenuSearchAndReturn() throws {
        let (model, store) = try makeModel()
        seed(store, ["note"])
        key(model, kVK_ANSI_K, .command)
        XCTAssertEqual(model.overlay, .actions)
        XCTAssertEqual(model.focus, .menuSearch)
        XCTAssertFalse(model.menuRows.contains { $0.id == "openInBrowser" }, "plain text has no Open in Browser")
        model.menuQuery = "pin"
        XCTAssertEqual(model.menuRows.map(\.title), ["Pin Entry"])
        key(model, kVK_Return)
        XCTAssertEqual(store.entries.first?.pinned, true)
        XCTAssertEqual(model.overlay, .none)
        key(model, kVK_ANSI_K, .command)
        key(model, kVK_Escape)
        XCTAssertEqual(model.overlay, .none)
        XCTAssertEqual(closes, 0, "Esc in the menu closes the menu, not the panel")
    }

    func testOpenInBrowserOnlyForWebLinks() throws {
        let (model, store) = try makeModel()
        seed(store, ["mailto:a@example.com"])
        XCTAssertFalse(key(model, kVK_ANSI_O, .command))
        XCTAssertTrue(opened.isEmpty)
        seed(store, ["https://example.com/page"])
        XCTAssertTrue(key(model, kVK_ANSI_O, .command))
        XCTAssertEqual(opened.map(\.absoluteString), ["https://example.com/page"])
        XCTAssertEqual(closes, 1)
    }

    func testDeleteEntrySelectsNeighbor() throws {
        let (model, store) = try makeModel()
        seed(store, ["a", "b", "c"])
        key(model, kVK_DownArrow) // b
        key(model, kVK_ANSI_X, .control)
        XCTAssertEqual(store.entries.map(\.text), ["c", "a"])
        XCTAssertEqual(model.selected?.text, "a")
        XCTAssertTrue(confirmations.isEmpty)
    }

    func testDeleteAllNeedsConfirmationAndKeepsPinned() throws {
        let (model, store) = try makeModel()
        seed(store, ["a", "b"])
        store.setPinned(true, id: store.entries[1].id)
        confirmAnswer = false
        key(model, kVK_ANSI_X, [.control, .shift])
        XCTAssertEqual(confirmations.count, 1)
        XCTAssertEqual(store.entries.count, 2, "cancelled")
        confirmAnswer = true
        key(model, kVK_ANSI_X, [.control, .shift])
        XCTAssertEqual(store.entries.map(\.text), ["a"])
    }

    func testDeleteEntriesRangeFlow() throws {
        let (model, store) = try makeModel()
        seed(store, ["old"])
        clock += 7200
        seed(store, ["new"])
        key(model, kVK_ANSI_X, [.shift, .command])
        XCTAssertEqual(model.overlay, .deleteRange)
        XCTAssertEqual(model.menuRows.first?.title, "Delete Last 5 Minutes")
        key(model, kVK_DownArrow) // Last Hour
        confirmAnswer = true
        key(model, kVK_Return)
        XCTAssertEqual(confirmations, ["Delete 1 entry from the last hour?"])
        XCTAssertEqual(store.entries.map(\.text), ["old"])
    }

    func testEditFlow() throws {
        let (model, store) = try makeModel()
        seed(store, ["draft"])
        key(model, kVK_ANSI_E, .command)
        XCTAssertEqual(model.overlay, .edit)
        XCTAssertEqual(model.editText, "draft")
        XCTAssertFalse(key(model, kVK_Return), "Return types a newline in the editor")
        model.editText = "#00ff00"
        key(model, kVK_ANSI_S, .command)
        XCTAssertEqual(store.entries.first?.text, "#00ff00")
        XCTAssertEqual(store.entries.first?.kind, .color)
        XCTAssertEqual(model.overlay, .none)
        // Esc cancels without saving.
        key(model, kVK_ANSI_E, .command)
        model.editText = "discarded"
        key(model, kVK_Escape)
        XCTAssertEqual(store.entries.first?.text, "#00ff00")
    }

    func testShareItems() throws {
        let (model, store) = try makeModel()
        seed(store, ["https://example.com"])
        key(model, kVK_ANSI_E, [.shift, .command])
        XCTAssertEqual((shared.first?.first as? URL)?.absoluteString, "https://example.com")
    }

    func testTypeDropdownSearchAndChoose() throws {
        let (model, store) = try makeModel()
        seed(store, ["plain", "#fff", "https://example.com"])
        key(model, kVK_ANSI_P, .command)
        XCTAssertEqual(model.overlay, .types)
        model.typeQuery = "col"
        XCTAssertEqual(model.typeOptions, [.color])
        key(model, kVK_Return)
        XCTAssertEqual(model.typeFilter, .color)
        XCTAssertEqual(model.flat.map(\.text), ["#fff"])
        XCTAssertEqual(model.overlay, .none)
    }

    func testInfoRows() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let image = ClipEntry(kind: .image, sourceName: "Preview", copiedAt: now, pixelWidth: 1015, pixelHeight: 707,
                              byteCount: 189_000)
        let rows = InfoPane.rows(for: image, now: now, calendar: calendar)
        XCTAssertEqual(rows.map(\.label), ["Source", "Content type", "Dimensions", "Image size", "Copied"])
        XCTAssertEqual(rows[2].value, "1015×707")
        XCTAssertTrue(rows[4].value.hasPrefix("Today at "))
        let link = ClipEntry(kind: .link, text: "https://example.com", charCount: 19)
        XCTAssertEqual(InfoPane.rows(for: link, now: now, calendar: calendar).map(\.label),
                       ["Source", "Content type", "Characters", "Copied"])
    }
}

@MainActor
final class PanelThumbnailTests: ClipboardTestCase {
    func testThumbnailIsDownsampledAndCachedPerSize() throws {
        let store = try makeStore()
        let entry = try XCTUnwrap(store.add(.image(pngData(width: 400, height: 200)), sourceBundleID: nil, sourceName: nil))
        let model = PanelModel(store: store)
        let small = try XCTUnwrap(model.image(for: entry, maxPixel: 64))
        XCTAssertEqual(small.size, NSSize(width: 64, height: 32))
        XCTAssertTrue(model.image(for: entry, maxPixel: 64) === small, "cached")
        XCTAssertEqual(model.image(for: entry, maxPixel: 1024)?.size, NSSize(width: 400, height: 200), "never upscaled")
    }
}

// MARK: Multi-select

extension PanelModelTests {
    func testCommandAndShiftClickSelection() throws {
        let (model, store) = try makeModel()
        seed(store, ["a", "b", "c", "d"])                    // list order: d c b a
        let ids = model.flat.map(\.id)
        model.click(ids[0], modifiers: [])
        XCTAssertFalse(model.isMulti)
        model.click(ids[2], modifiers: .command)
        XCTAssertEqual(model.markedEntries.map(\.text), ["d", "b"], "⌘ adds to the current selection")
        model.click(ids[2], modifiers: .command)
        XCTAssertFalse(model.isMulti, "removing down to one leaves a single selection")
        XCTAssertEqual(model.selected?.text, "d")
        model.click(ids[3], modifiers: .shift)
        XCTAssertEqual(model.markedEntries.map(\.text), ["d", "c", "b", "a"], "⇧ selects the range from the anchor")
        model.click(ids[1], modifiers: [])
        XCTAssertFalse(model.isMulti, "a plain click selects one")
        XCTAssertEqual(model.selected?.text, "c")
    }

    func testKeyboardSelectionAndEscape() throws {
        let (model, store) = try makeModel()
        seed(store, ["a", "b", "c"])
        key(model, kVK_DownArrow, .shift)
        XCTAssertEqual(model.markedEntries.map(\.text), ["c", "b"])
        key(model, kVK_Escape)
        XCTAssertFalse(model.isMulti)
        XCTAssertEqual(closes, 0, "the first Escape only clears the selection")
        XCTAssertTrue(key(model, kVK_ANSI_A, .command))
        XCTAssertEqual(model.markedEntries.count, 3)
        model.query = "a"
        XCTAssertTrue(model.marked.isEmpty, "typing a filter clears the selection")
        XCTAssertFalse(key(model, kVK_ANSI_A, .command), "⌘A selects the filter text while it has some")
    }

    func testCopyManyJoinsTextInListOrder() throws {
        let (model, store) = try makeModel()
        seed(store, ["one", "two", "three"])
        model.selectAll()
        XCTAssertEqual(model.availableActions, ClipAction.multiActions)
        XCTAssertTrue(key(model, kVK_ANSI_C, .command))
        XCTAssertEqual(pasteboard.string(forType: .string), "three\ntwo\none")
        XCTAssertEqual(closes, 1)
        XCTAssertEqual(store.entries.map(\.text), ["three", "two", "one"], "promotion keeps the order")
    }

    func testCopyManyWithImageWritesOneItemPerEntry() throws {
        let (model, store) = try makeModel()
        seed(store, ["note"])
        clock += 1
        store.add(.image(pngData(width: 4, height: 4)), sourceBundleID: nil, sourceName: nil)
        model.selectAll()
        model.perform(.copy)
        XCTAssertEqual(pasteboard.pasteboardItems?.count, 2)
        XCTAssertNotNil(pasteboard.pasteboardItems?.first?.data(forType: .png))
        XCTAssertEqual(pasteboard.pasteboardItems?.last?.string(forType: .string), "note")
    }

    func testDeleteAndPinMany() throws {
        let (model, store) = try makeModel()
        seed(store, ["a", "b", "c"])
        let ids = model.flat.map(\.id)
        model.click(ids[0], modifiers: [])
        model.click(ids[1], modifiers: .command)
        model.perform(.pin)
        XCTAssertEqual(store.entries.filter(\.pinned).count, 2)
        XCTAssertEqual(ClipAction.pin.title(for: model.markedEntries, appName: "X"), "Unpin 2 Entries")
        model.perform(.pin)
        XCTAssertEqual(store.entries.filter(\.pinned).count, 0, "all pinned: the action unpins")

        confirmAnswer = false
        key(model, kVK_Delete, .command)
        XCTAssertEqual(confirmations.last, "Delete 2 entries?")
        XCTAssertEqual(store.entries.count, 3, "declined: nothing deleted")
        confirmAnswer = true
        model.perform(.delete)
        XCTAssertEqual(store.entries.map(\.text), ["a"])
        XCTAssertFalse(model.isMulti)
    }

    func testStaleAnchorAndSingleActionsInMulti() throws {
        let (model, store) = try makeModel()
        seed(store, ["a", "b", "c", "d"])                    // d c b a
        let ids = model.flat.map(\.id)
        model.click(ids[3], modifiers: [])                    // anchor on "a"
        model.reset(target: nil)
        model.click(ids[1], modifiers: .shift)
        XCTAssertEqual(model.markedEntries.map(\.text), ["d", "c"], "range starts at the top row after reopening")

        model.click(ids[0], modifiers: [])
        model.query = "c"
        model.query = ""
        model.click(ids[2], modifiers: .shift)
        XCTAssertEqual(model.markedEntries.map(\.text), ["d", "c", "b"])

        model.perform(.edit)
        XCTAssertEqual(model.overlay, .none, "edit is ignored while several are selected")
    }

    func testCommandCommaOpensSettings() throws {
        let (model, _) = try makeModel()
        var opened = 0
        model.openSettings = { opened += 1 }
        XCTAssertTrue(key(model, kVK_ANSI_Comma, .command))
        XCTAssertEqual(opened, 1)
    }
}
