// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox
import XCTest
@testable import NookCore

final class ShortcutTests: XCTestCase {
    func testDictionaryRoundTrip() throws {
        let s = Shortcut(keyCode: kVK_LeftArrow, modifierFlags: [.option, .command])
        let dict = s.dictionary
        XCTAssertEqual(Set(dict.keys), ["keyCode", "modifierFlags"])
        XCTAssertEqual(dict["keyCode"] as? Int, kVK_LeftArrow)
        XCTAssertEqual(dict["modifierFlags"] as? UInt, NSEvent.ModifierFlags([.option, .command]).rawValue)
        XCTAssertEqual(Shortcut(dictionary: dict), s)
    }

    func testDecodesMASShortcutStyleNSNumbers() {
        // What a plist-backed defaults read returns.
        let dict: [String: Any] = ["keyCode": NSNumber(value: kVK_ANSI_F), "modifierFlags": NSNumber(value: 1_572_864)]
        let s = Shortcut(dictionary: dict)
        XCTAssertEqual(s?.keyCode, kVK_ANSI_F)
        XCTAssertEqual(s?.modifierFlags, [.option, .command])
    }

    func testRejectsMalformedDictionaries() {
        XCTAssertNil(Shortcut(dictionary: nil))
        XCTAssertNil(Shortcut(dictionary: [:]))
        XCTAssertNil(Shortcut(dictionary: ["keyCode": "12", "modifierFlags": 0]))
        XCTAssertNil(Shortcut(dictionary: ["keyCode": 12]))
        XCTAssertNil(Shortcut(dictionary: ["keyCode": -1, "modifierFlags": 0]))
        XCTAssertNil(Shortcut(dictionary: ["keyCode": 70_000, "modifierFlags": 0]))
    }

    func testIrrelevantModifiersAreDropped() {
        let s = Shortcut(keyCode: kVK_UpArrow, modifierFlags: [.control, .function, .numericPad, .capsLock])
        XCTAssertEqual(s.modifierFlags, [.control])
        XCTAssertEqual(s, Shortcut(keyCode: kVK_UpArrow, modifierFlags: .control))
    }

    func testDisplayStrings() {
        XCTAssertEqual(Shortcut(keyCode: kVK_LeftArrow, modifierFlags: [.command, .option]).displayString, "⌥⌘←")
        XCTAssertEqual(Shortcut(keyCode: kVK_Return, modifierFlags: [.control, .option]).displayString, "⌃⌥↩")
        XCTAssertEqual(Shortcut(keyCode: kVK_Space, modifierFlags: [.shift, .command]).displayString, "⇧⌘Space")
        XCTAssertEqual(Shortcut(keyCode: kVK_ANSI_Z, modifierFlags: [.command, .shift, .option, .control]).displayString, "⌃⌥⇧⌘Z")
        XCTAssertEqual(Shortcut(keyCode: kVK_F5, modifierFlags: []).displayString, "F5")
        XCTAssertEqual(Shortcut(keyCode: 0x7F, modifierFlags: .command).displayString, "⌘#127")
    }

    func testCarbonModifierMapping() {
        let pairs: [(NSEvent.ModifierFlags, Int)] = [
            (.command, cmdKey), (.option, optionKey), (.control, controlKey), (.shift, shiftKey),
        ]
        for (cocoa, carbon) in pairs {
            XCTAssertEqual(Shortcut.carbonModifiers(from: cocoa), UInt32(carbon))
            XCTAssertEqual(Shortcut.cocoaModifiers(fromCarbon: UInt32(carbon)), cocoa)
        }
        let all: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
        XCTAssertEqual(Shortcut.carbonModifiers(from: all), UInt32(cmdKey | optionKey | controlKey | shiftKey))
        XCTAssertEqual(Shortcut.cocoaModifiers(fromCarbon: Shortcut.carbonModifiers(from: all)), all)
        XCTAssertEqual(Shortcut.carbonModifiers(from: [.function, .capsLock]), 0)
    }

    func testGlobalShortcutValidity() {
        XCTAssertTrue(Shortcut(keyCode: kVK_ANSI_A, modifierFlags: .command).isValidGlobalShortcut)
        XCTAssertTrue(Shortcut(keyCode: kVK_F1, modifierFlags: []).isValidGlobalShortcut)
        XCTAssertFalse(Shortcut(keyCode: kVK_ANSI_A, modifierFlags: []).isValidGlobalShortcut)
    }
}
