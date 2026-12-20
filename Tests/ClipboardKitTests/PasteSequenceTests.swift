// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import ClipboardKit

@MainActor
final class PasteSequenceTests: XCTestCase {
    var entries = (0..<3).map { ClipEntry(kind: .text, text: "e\($0)") }
    var now = Date(timeIntervalSince1970: 0)

    func makeSequence() -> PasteSequence {
        PasteSequence(timeout: 60, now: { [unowned self] in self.now }) { [unowned self] in self.entries }
    }

    func testOrderIsNewestFirstFromSnapshot() {
        let seq = makeSequence()
        XCTAssertEqual(seq.next()?.text, "e0")
        // Promotion after a paste reorders the store; the snapshot keeps the sequence stable.
        entries.insert(entries.remove(at: 0), at: 2)
        now += 5
        XCTAssertEqual(seq.next()?.text, "e1")
        now += 5
        XCTAssertEqual(seq.next()?.text, "e2")
        now += 5
        XCTAssertNil(seq.next())
    }

    func testTimeoutRestartsFromNewest() {
        let seq = makeSequence()
        XCTAssertEqual(seq.next()?.text, "e0")
        now += 30
        XCTAssertEqual(seq.next()?.text, "e1")
        now += 61
        XCTAssertEqual(seq.next()?.text, "e0")
    }

    func testDeletedEntriesAreSkipped() {
        let seq = makeSequence()
        XCTAssertEqual(seq.next()?.text, "e0")
        entries.remove(at: 1)
        XCTAssertEqual(seq.next()?.text, "e2")
    }

    func testLoadedQueueOrder() {
        let seq = makeSequence()
        seq.load([entries[2], entries[0]])
        XCTAssertEqual(seq.next()?.text, "e2")
        XCTAssertEqual(seq.next()?.text, "e0")
        XCTAssertNil(seq.next())
    }
}
