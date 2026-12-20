// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import MemoryKit

final class MemoryMathTests: XCTestCase {
    private let page: UInt64 = 16384
    private let gib: UInt64 = 1 << 30

    func testUsageFromFixedPageCounts() {
        let pages = VMPages(active: 100, inactive: 50, speculative: 10, wired: 40, compressed: 30, purgeable: 5, external: 15)
        let u = MemoryMath.usage(pages: pages, pageSize: page, total: 1000 * page, swapUsed: 7, pressureLevel: 1)
        // used = 100+50+10+40+30-5-15 = 210 pages
        XCTAssertEqual(u.used, 210 * page)
        XCTAssertEqual(u.wired, 40 * page)
        XCTAssertEqual(u.compressed, 30 * page)
        XCTAssertEqual(u.app, 140 * page)        // 210 - 40 - 30
        XCTAssertEqual(u.free, 790 * page)       // 1000 - 210
        XCTAssertEqual(u.swapUsed, 7)
        XCTAssertEqual(u.percent, 21)
        XCTAssertEqual(u.fraction, 0.21, accuracy: 1e-9)
        XCTAssertEqual(u.pressure, .normal)
    }

    func testNeverUnderflowsOnBadSamples() {
        // Cache larger than gross, and wired+compressed larger than used.
        let odd = MemoryMath.usage(pages: VMPages(active: 1, wired: 2, purgeable: 50), pageSize: page, total: 10 * page)
        XCTAssertEqual(odd.used, 0)
        XCTAssertEqual(odd.app, 0)
        XCTAssertEqual(odd.free, 10 * page)
        // Used above total is clamped to total.
        let over = MemoryMath.usage(pages: VMPages(active: 100), pageSize: page, total: 10 * page)
        XCTAssertEqual(over.used, 10 * page)
        XCTAssertEqual(over.free, 0)
        XCTAssertEqual(over.percent, 100)
        XCTAssertEqual(MemoryMath.usage(pages: VMPages(), pageSize: page, total: 0).fraction, 0)
    }

    func testPressureMapping() {
        XCTAssertEqual(MemoryPressure(level: 1), .normal)
        XCTAssertEqual(MemoryPressure(level: 2), .warning)
        XCTAssertEqual(MemoryPressure(level: 4), .critical)
        XCTAssertEqual(MemoryPressure(level: 0), .normal)
        XCTAssertEqual(MemoryPressure(level: 3), .normal)
        XCTAssertEqual(MemoryPressure(level: 4).label, "Critical")
        XCTAssertEqual(MemoryMath.usage(pages: VMPages(), pageSize: page, total: gib, pressureLevel: 2).pressure, .warning)
    }

    func testMemoryLevelBecomesPressurePercent() {
        XCTAssertEqual(MemoryMath.usage(pages: VMPages(), pageSize: page, total: gib, memoryLevel: 30).pressurePercent, 70)
        XCTAssertNil(MemoryMath.usage(pages: VMPages(), pageSize: page, total: gib, memoryLevel: 101).pressurePercent)
        XCTAssertNil(MemoryMath.usage(pages: VMPages(), pageSize: page, total: gib).pressurePercent)
    }

    func testNeedleStaysInsideItsLevelThird() {
        XCTAssertEqual(MemoryPressure.normal.needle(percent: nil), 1.0 / 6, accuracy: 1e-9)
        XCTAssertEqual(MemoryPressure.warning.needle(percent: nil), 0.5, accuracy: 1e-9)
        XCTAssertEqual(MemoryPressure.critical.needle(percent: 100), 1, accuracy: 1e-9)
        XCTAssertEqual(MemoryPressure.normal.needle(percent: 500), 1.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(MemoryPressure.warning.needle(percent: -5), 1.0 / 3, accuracy: 1e-9)
    }

    func testByteFormattingMatchesScreenshotStyle() {
        XCTAssertEqual(MemoryMath.format(bytes: UInt64(12.98 * Double(gib))), "12.98 GB")
        XCTAssertEqual(MemoryMath.format(bytes: 3 * gib), "3.00 GB")
        XCTAssertEqual(MemoryMath.format(bytes: UInt64(668.5 * 1_048_576)), "668.5 MB")
        XCTAssertEqual(MemoryMath.format(bytes: 495 * 1_048_576), "495 MB")
        XCTAssertEqual(MemoryMath.format(bytes: 512 * 1024), "512 KB")
        XCTAssertEqual(MemoryMath.format(bytes: 0), "0 KB")
    }

    func testLiveReaderIsPlausible() throws {
        let u = try XCTUnwrap(MemoryReader.read())
        XCTAssertEqual(u.total, ProcessInfo.processInfo.physicalMemory)
        XCTAssertGreaterThan(u.used, 0)
        XCTAssertLessThanOrEqual(u.used, u.total)
        XCTAssertEqual(u.used, u.app + u.wired + u.compressed)
        XCTAssertEqual(u.free, u.total - u.used)
        XCTAssertTrue((0...100).contains(u.percent))
    }
}

final class HistoryTests: XCTestCase {
    func testFillsThenWrapsKeepingNewestInOrder() {
        var h = History<Int>(capacity: 3)
        XCTAssertEqual(h.values, [])
        h.append(1); h.append(2)
        XCTAssertEqual(h.values, [1, 2])
        h.append(3); h.append(4); h.append(5)
        XCTAssertEqual(h.values, [3, 4, 5])
        XCTAssertEqual(h.count, 3)
        for i in 6...10 { h.append(i) }
        XCTAssertEqual(h.values, [8, 9, 10])
    }

    func testDefaultCapacityIs120() {
        var h = History<Double>()
        for i in 0..<250 { h.append(Double(i)) }
        XCTAssertEqual(h.capacity, 120)
        XCTAssertEqual(h.values.count, 120)
        XCTAssertEqual(h.values.first, 130)
        XCTAssertEqual(h.values.last, 249)
    }
}

@MainActor
final class MenuBarLabelTests: XCTestCase {
    func testImageIsTemplateTwoLineHeightAndGrowsWithValue() {
        let narrow = MenuBarLabel.image(percent: 5)
        let wide = MenuBarLabel.image(percent: 100)
        XCTAssertTrue(narrow.isTemplate)
        XCTAssertEqual(narrow.size.height, 22)
        XCTAssertGreaterThan(wide.size.width, narrow.size.width)
        XCTAssertGreaterThan(MenuBarLabel.image(percent: nil).size.width, 0)
    }
}
