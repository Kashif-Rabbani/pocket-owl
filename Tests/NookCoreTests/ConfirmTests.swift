// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import XCTest
@testable import NookCore

@MainActor
final class ConfirmTests: XCTestCase {
    func testCancelIsTheDefaultButton() {
        let alert = Confirm.makeAlert(title: "Force quit X?", detail: "d", button: "Force Quit")
        XCTAssertEqual(alert.messageText, "Force quit X?")
        XCTAssertEqual(alert.buttons.map(\.title), ["Cancel", "Force Quit"])
        XCTAssertEqual(alert.buttons[0].keyEquivalent, "\r")
        XCTAssertEqual(alert.buttons[1].keyEquivalent, "")
        XCTAssertTrue(alert.buttons[1].hasDestructiveAction)
        XCTAssertEqual(alert.alertStyle, .warning)
    }
}
