import AppKit
import Carbon.HIToolbox
import XCTest
@testable import NookCore

/// A registered hotkey swallows its key, so while any recorder records every hotkey must be
/// unregistered, and registered again afterwards.
@MainActor
final class HotKeySuspendTests: XCTestCase {
    // ⌃⌥⇧⌘F19: unlikely to clash with anything on the machine running the tests.
    let combo = Shortcut(keyCode: kVK_F19, modifierFlags: [.control, .option, .shift, .command])
    let center = HotKeyCenter.shared

    override func tearDown() {
        center.setSuspended(false)
        center.unregister(id: "test.a")
        center.unregister(id: "test.b")
    }

    func testRecordingNotificationSuspendsAndRestores() {
        XCTAssertTrue(center.register(id: "test.a", shortcut: combo) {})
        NotificationCenter.default.post(name: HotKeyCenter.recordingNotification, object: true)
        XCTAssertTrue(center.isSuspended)
        XCTAssertFalse(center.isRegistered(id: "test.a"))
        NotificationCenter.default.post(name: HotKeyCenter.recordingNotification, object: false)
        XCTAssertFalse(center.isSuspended)
        XCTAssertTrue(center.isRegistered(id: "test.a"))
    }

    func testChangesWhileSuspendedApplyOnResume() {
        XCTAssertTrue(center.register(id: "test.a", shortcut: combo) {})
        center.setSuspended(true)
        center.unregister(id: "test.a")   // cleared while recording
        XCTAssertTrue(center.register(id: "test.b", shortcut: combo) {})  // set while recording
        XCTAssertFalse(center.isRegistered(id: "test.b"))
        center.setSuspended(false)
        XCTAssertFalse(center.isRegistered(id: "test.a"))
        XCTAssertTrue(center.isRegistered(id: "test.b"))
    }

    func testRecorderViewPostsRecordingState() {
        var seen: [Bool] = []
        let token = NotificationCenter.default.addObserver(forName: HotKeyCenter.recordingNotification, object: nil, queue: nil) {
            if let b = $0.object as? Bool { seen.append(b) }
        }
        defer { NotificationCenter.default.removeObserver(token); center.setSuspended(false) }
        let view = ShortcutRecorderView(frame: .zero)
        view.isRecording = true
        view.isRecording = false
        XCTAssertEqual(seen, [true, false])
    }
}
