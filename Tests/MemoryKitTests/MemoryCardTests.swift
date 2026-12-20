// SPDX-License-Identifier: GPL-3.0-or-later
import NookCore
import XCTest
@testable import MemoryKit

final class MemoryCardTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        suiteName = "nook.test.memory.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testMenuBarVisibilityDefaultsOnAndPersists() {
        let key = MemoryFeature.showMenuBarItemKey
        XCTAssertEqual(key.name, "memory.showMenuBarItem")
        XCTAssertTrue(NookCore.Settings(defaults: defaults)[key])
        NookCore.Settings(defaults: defaults)[key] = false
        XCTAssertFalse(NookCore.Settings(defaults: defaults)[key], "a new Settings on the same suite reads the saved value")
    }

    func testMenuBarVisibilitySanitizesGarbage() {
        defaults.set("nope", forKey: MemoryFeature.showMenuBarItemKey.name)
        XCTAssertTrue(NookCore.Settings(defaults: defaults)[MemoryFeature.showMenuBarItemKey])
    }

    func testSummary() {
        let gib: UInt64 = 1 << 30
        let usage = MemoryUsage(total: 16 * gib, used: 13 * gib, app: 0, wired: 0, compressed: 0, free: 3 * gib,
                                swapUsed: 0, pressure: .normal)
        XCTAssertEqual(MemoryMath.summary(usage), "Pressure Normal · 13.0 / 16 GB")
    }
}
