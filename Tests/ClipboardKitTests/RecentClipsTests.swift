// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import ClipboardKit

final class RecentClipsTests: XCTestCase {
    private func entry(_ text: String, _ t: TimeInterval, pinned: Bool = false) -> ClipEntry {
        ClipEntry(kind: .text, text: text, copiedAt: Date(timeIntervalSince1970: t), pinned: pinned)
    }

    func testNewestFirstLimitThree() {
        let items = [entry("a", 1), entry("d", 4), entry("b", 2), entry("c", 3)]
        XCTAssertEqual(ClipboardStore.recent(items, limit: 3).map(\.title), ["d", "c", "b"])
    }

    func testPinnedListedOnceByRecency() {
        let pinned = entry("old pinned", 1, pinned: true)
        let items = [entry("new", 5), pinned, pinned, entry("mid", 3)]
        XCTAssertEqual(ClipboardStore.recent(items, limit: 3).map(\.title), ["new", "mid", "old pinned"])
    }

    func testEmptyAndZeroLimit() {
        XCTAssertTrue(ClipboardStore.recent([], limit: 3).isEmpty)
        XCTAssertTrue(ClipboardStore.recent([entry("a", 1)], limit: 0).isEmpty)
    }
}
