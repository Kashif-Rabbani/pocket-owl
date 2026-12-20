// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import KeepAwakeKit

@MainActor
final class KeepAwakeStatusTextTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func testIdleAndIndefinite() {
        XCTAssertEqual(KeepAwakeFeature.statusText(active: false, endDate: now.addingTimeInterval(600), now: now), "Idle")
        XCTAssertEqual(KeepAwakeFeature.statusText(active: true, endDate: nil, now: now), "Awake")
    }

    func testMinutesLeftRoundUp() {
        XCTAssertEqual(KeepAwakeFeature.statusText(active: true, endDate: now.addingTimeInterval(42 * 60), now: now), "Awake · 42m left")
        XCTAssertEqual(KeepAwakeFeature.statusText(active: true, endDate: now.addingTimeInterval(41 * 60 + 1), now: now), "Awake · 42m left")
        XCTAssertEqual(KeepAwakeFeature.statusText(active: true, endDate: now.addingTimeInterval(-5), now: now), "Awake · 0m left")
    }

    func testHours() {
        XCTAssertEqual(KeepAwakeFeature.statusText(active: true, endDate: now.addingTimeInterval(65 * 60), now: now), "Awake · 1h 05m left")
        XCTAssertEqual(KeepAwakeFeature.statusText(active: true, endDate: now.addingTimeInterval(120 * 60), now: now), "Awake · 2h 00m left")
    }
}
