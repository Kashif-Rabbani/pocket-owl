// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import WindowKit

@MainActor
final class QuickLayoutTests: XCTestCase {
    func testActionsAreTheTwelveInSpecOrder() {
        XCTAssertEqual(WindowFeature.quickLayoutActions, [
            .leftHalf, .rightHalf, .topHalf, .bottomHalf, .maximize, .almostMaximize,
            .topLeft, .topRight, .bottomLeft, .bottomRight, .center, .restore,
        ])
    }

    func testValidTargetRefusesNilOwnAndInvalidPIDs() {
        XCTAssertNil(WindowFeature.validTarget(nil, ownPID: 100))
        XCTAssertNil(WindowFeature.validTarget(100, ownPID: 100))
        XCTAssertNil(WindowFeature.validTarget(0, ownPID: 100))
        XCTAssertNil(WindowFeature.validTarget(-1, ownPID: 100))
        XCTAssertEqual(WindowFeature.validTarget(42, ownPID: 100), 42)
    }

    func testPerformRefusesNookAndNil() {
        XCTAssertFalse(WindowFeature.shared.perform(.leftHalf, onPID: nil))
        XCTAssertFalse(WindowFeature.shared.perform(.leftHalf, onPID: ProcessInfo.processInfo.processIdentifier))
    }

    func testHintText() {
        XCTAssertEqual(QuickLayoutView.hintText(left: "⌥⌘←", maximize: "⌥⌘F"), "⌥⌘← Left Half · ⌥⌘F Maximize")
        XCTAssertEqual(QuickLayoutView.hintText(left: nil, maximize: "⌥⌘F"), "⌥⌘F Maximize")
        XCTAssertEqual(QuickLayoutView.hintText(left: nil, maximize: nil), "No layout shortcuts set")
    }
}
