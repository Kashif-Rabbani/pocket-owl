// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox
import XCTest
@testable import NookCore

@MainActor
final class ShortcutRecorderViewTests: XCTestCase {
    final class Observer: NSObject {
        var changes: [Bool] = []
        override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                   change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
            if keyPath == "recording", let new = change?[.newKey] as? Bool { changes.append(new) }
        }
    }

    func testRecordingIsKVOCompliant() {
        let view = ShortcutRecorderView(frame: .zero)
        let observer = Observer()
        view.addObserver(observer, forKeyPath: "recording", options: [.new], context: nil)
        defer { view.removeObserver(observer, forKeyPath: "recording") }
        view.isRecording = true
        view.isRecording = false
        XCTAssertEqual(observer.changes, [true, false])
        XCTAssertEqual(view.value(forKey: "recording") as? Bool, false)
    }

    func testRecordsComboWithModifier() {
        let view = ShortcutRecorderView(frame: .zero)
        var reported: [Shortcut?] = []
        view.onChange = { reported.append($0) }
        XCTAssertFalse(view.handleKey(keyCode: kVK_ANSI_A, modifierFlags: .command), "ignored while idle")
        view.isRecording = true
        XCTAssertTrue(view.handleKey(keyCode: kVK_LeftArrow, modifierFlags: [.option, .command, .function]))
        XCTAssertFalse(view.isRecording)
        XCTAssertEqual(view.shortcut, Shortcut(keyCode: kVK_LeftArrow, modifierFlags: [.option, .command]))
        XCTAssertEqual(reported, [Shortcut(keyCode: kVK_LeftArrow, modifierFlags: [.option, .command])])
    }

    func testEscapeCancelsAndDeleteClears() {
        let view = ShortcutRecorderView(frame: .zero)
        let existing = Shortcut(keyCode: kVK_ANSI_V, modifierFlags: .command)
        view.shortcut = existing
        view.isRecording = true
        XCTAssertTrue(view.handleKey(keyCode: kVK_Escape, modifierFlags: []))
        XCTAssertFalse(view.isRecording)
        XCTAssertEqual(view.shortcut, existing)

        view.isRecording = true
        XCTAssertTrue(view.handleKey(keyCode: kVK_Delete, modifierFlags: []))
        XCTAssertFalse(view.isRecording)
        XCTAssertNil(view.shortcut)
    }

    func testRejectsBareKeysAndValidatorFailures() {
        let view = ShortcutRecorderView(frame: .zero)
        view.validator = { $0.keyCode != kVK_ANSI_Q }
        view.isRecording = true
        view.handleKey(keyCode: kVK_ANSI_A, modifierFlags: [])
        XCTAssertTrue(view.isRecording)
        view.handleKey(keyCode: kVK_ANSI_Q, modifierFlags: .command)
        XCTAssertTrue(view.isRecording)
        XCTAssertNil(view.shortcut)
        view.isRecording = false
    }
}
