// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import StorageKit

final class DiskCapacityTests: XCTestCase {
    func testPurgeableAndUsed() {
        let d = DiskCapacity(name: "Macintosh HD", total: 494_000, importantFree: 29_000, rawFree: 23_900)
        XCTAssertEqual(d.purgeable, 5_100)
        XCTAssertEqual(d.available, 29_000)
        XCTAssertEqual(d.used, 465_000)
        XCTAssertEqual(d.usedFraction, 465_000.0 / 494_000.0, accuracy: 1e-9)
    }

    func testPurgeableNeverNegative() {
        let d = DiskCapacity(name: "X", total: 100, importantFree: 10, rawFree: 40)
        XCTAssertEqual(d.purgeable, 0)
    }

    func testClampsBadReadings() {
        let over = DiskCapacity(name: "X", total: 100, importantFree: 150, rawFree: 120)
        XCTAssertEqual(over.available, 100)
        XCTAssertEqual(over.used, 0)
        let negative = DiskCapacity(name: "X", total: 100, importantFree: -5, rawFree: 0)
        XCTAssertEqual(negative.available, 0)
        XCTAssertEqual(negative.used, 100)
        XCTAssertEqual(DiskCapacity(name: "X", total: 0, importantFree: 0, rawFree: 0).usedFraction, 0)
    }

    func testReaderReturnsSaneValuesForTempVolume() throws {
        let d = try XCTUnwrap(DiskCapacity.read(volume: FileManager.default.temporaryDirectory))
        XCTAssertGreaterThan(d.total, 0)
        XCTAssertFalse(d.name.isEmpty)
        XCTAssertLessThanOrEqual(d.used, d.total)
        XCTAssertGreaterThanOrEqual(d.purgeable, 0)
    }
}

final class PromptBuilderTests: XCTestCase {
    func testPromptHasSizesTildePathsAndNoHomePath() {
        let home = URL(fileURLWithPath: "/Users/jdoe-secret")
        let result = ScanResult(
            home: home,
            safe: [Finding(path: "Library/Developer/Xcode/DerivedData", title: "Xcode DerivedData",
                           bytes: 9_800_000_000, explanation: "Xcode build output.")],
            yourCall: [Finding(path: ".android/avd", title: "Android emulators", bytes: 24_000_000_000,
                               explanation: "Emulator images."),
                       Finding(path: "git/evil\nname", title: "Large project: ~/git/evil\nname", bytes: 2_000_000_000,
                               explanation: "x")],
            biggest: [Finding(path: "git", title: "git", bytes: 60_000_000_000, explanation: ""),
                      Finding(path: "git/app", title: "app", bytes: 20_000_000_000, explanation: "", level: 1)],
            unreadable: 4, totalBytes: 210_000_000_000)
        let disk = DiskCapacity(name: "Macintosh HD", total: 494_000_000_000, importantFree: 29_000_000_000,
                                rawFree: 23_900_000_000)
        let text = PromptBuilder.build(disk: disk, result: result)

        XCTAssertTrue(text.contains("~/Library/Developer/Xcode/DerivedData"))
        XCTAssertTrue(text.contains("~/.android/avd"))
        XCTAssertTrue(text.contains(Bytes.format(9_800_000_000)))
        XCTAssertTrue(text.contains(Bytes.format(24_000_000_000)))
        XCTAssertTrue(text.contains("Safe to clear"))
        XCTAssertTrue(text.contains("Big, but your call, about \(Bytes.format(26_000_000_000))"))
        XCTAssertTrue(text.contains("94% full"))
        XCTAssertTrue(text.contains("  - \(Bytes.format(20_000_000_000))  ~/git/app"), "drill-down is indented")
        XCTAssertTrue(text.contains("4 folders could not be read"))
        XCTAssertTrue(text.hasSuffix(PromptBuilder.question))
        XCTAssertFalse(text.contains("/Users"))
        XCTAssertFalse(text.contains("jdoe"))
        XCTAssertFalse(text.contains("evil\nname"), "file names stay on one line")
        XCTAssertTrue(text.contains("~/git/evil name"))
    }

    func testPromptWithoutDiskOrFindings() {
        let r = ScanResult(home: URL(fileURLWithPath: "/Users/a"), safe: [], yourCall: [], biggest: [],
                           unreadable: 0, totalBytes: 0)
        let text = PromptBuilder.build(disk: nil, result: r)
        XCTAssertFalse(text.contains("Safe to clear"))
        XCTAssertFalse(text.contains("full:"))
        XCTAssertTrue(text.hasSuffix(PromptBuilder.question))
    }
}

@MainActor
final class AnalyzerModelTests: XCTestCase {
    func testProtectedFindingsAreNotSelectable() {
        let m = AnalyzerModel(home: FileManager.default.temporaryDirectory)
        XCTAssertEqual(m.phase, .idle)
        XCTAssertFalse(m.isSelectable(Finding(path: "Downloads", title: "", bytes: 1, explanation: "")))
        XCTAssertFalse(m.isSelectable(Finding(path: "Library/Application Support", title: "", bytes: 1, explanation: "")))
        XCTAssertFalse(m.isSelectable(Finding(path: "Library/Messages/Attachments", title: "", bytes: 1, explanation: "")))
        XCTAssertFalse(m.isSelectable(Finding(path: ".Trash", title: "", bytes: 1, explanation: "")))
        XCTAssertTrue(m.isSelectable(Finding(path: "Library/Caches/com.app", title: "", bytes: 1, explanation: "")))
    }

    func testFacadeIsSingleton() {
        XCTAssertTrue(StorageFeature.shared === StorageFeature.shared)
    }
}
