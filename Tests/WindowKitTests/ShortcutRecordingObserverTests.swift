// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Pocket Owl.
/// ShortcutRecordingObserverTests.swift

import XCTest
@testable import WindowKit

class ShortcutRecordingObserverTests: XCTestCase {

    func testPostsRecordingChangesForObservedShortcutViews() {
        let observer = ShortcutRecordingObserver()
        let firstShortcutView = MASShortcutView()
        let secondShortcutView = MASShortcutView()
        var recordingChanges = [Bool]()
        let notificationObserver = NotificationCenter.default.addObserver(
            forName: .shortcutRecording,
            object: nil,
            queue: nil
        ) { notification in
            recordingChanges.append(notification.object as! Bool)
        }
        defer {
            NotificationCenter.default.removeObserver(notificationObserver)
            firstShortcutView.setValue(false, forKey: "recording")
            secondShortcutView.setValue(false, forKey: "recording")
        }

        observer.observe([firstShortcutView, secondShortcutView])

        firstShortcutView.setValue(true, forKey: "recording")
        firstShortcutView.setValue(false, forKey: "recording")
        secondShortcutView.setValue(true, forKey: "recording")
        secondShortcutView.setValue(false, forKey: "recording")

        XCTAssertEqual(recordingChanges, [true, false, true, false])
    }

    func testPostsRecordingChangesForWindowActionShortcutViews() {
        let observer = ShortcutRecordingObserver()
        let shortcutView = WindowActionShortcutView()
        var recordingChanges = [Bool]()
        let notificationObserver = NotificationCenter.default.addObserver(
            forName: .shortcutRecording,
            object: nil,
            queue: nil
        ) { notification in
            recordingChanges.append(notification.object as! Bool)
        }
        defer {
            NotificationCenter.default.removeObserver(notificationObserver)
            shortcutView.isRecording = false
        }

        observer.observe([shortcutView])

        shortcutView.isRecording = true
        shortcutView.isRecording = false

        XCTAssertEqual(recordingChanges, [true, false])
    }

    func testRecordingAMouseButtonEndsRecording() throws {
        let observer = ShortcutRecordingObserver()
        let shortcutView = WindowActionShortcutView()
        var recordingChanges = [Bool]()
        let notificationObserver = NotificationCenter.default.addObserver(
            forName: .shortcutRecording,
            object: nil,
            queue: nil
        ) { notification in
            recordingChanges.append(notification.object as! Bool)
        }
        defer {
            NotificationCenter.default.removeObserver(notificationObserver)
            shortcutView.isRecording = false
        }
        let cgEvent = try XCTUnwrap(CGEvent(mouseEventSource: nil, mouseType: .otherMouseDown,
                                            mouseCursorPosition: .zero, mouseButton: .center))
        cgEvent.setIntegerValueField(.mouseEventButtonNumber, value: 3)
        let buttonPress = try XCTUnwrap(NSEvent(cgEvent: cgEvent))

        observer.observe([shortcutView])
        shortcutView.setValue(true, forKey: "recording")

        XCTAssertTrue(shortcutView.recordMouseButton(buttonPress))
        XCTAssertEqual(recordingChanges, [true, false])
    }

    func testObservingSameShortcutViewTwiceDoesNotDuplicateNotifications() {
        let observer = ShortcutRecordingObserver()
        let shortcutView = MASShortcutView()
        var recordingChanges = [Bool]()
        let notificationObserver = NotificationCenter.default.addObserver(
            forName: .shortcutRecording,
            object: nil,
            queue: nil
        ) { notification in
            recordingChanges.append(notification.object as! Bool)
        }
        defer {
            NotificationCenter.default.removeObserver(notificationObserver)
            shortcutView.setValue(false, forKey: "recording")
        }

        observer.observe([shortcutView])
        observer.observe([shortcutView])

        shortcutView.setValue(true, forKey: "recording")
        shortcutView.setValue(false, forKey: "recording")

        XCTAssertEqual(recordingChanges, [true, false])
    }

    func testOverlappingShortcutRecordingsStayActiveUntilAllViewsStopRecording() {
        let observer = ShortcutRecordingObserver()
        let firstShortcutView = MASShortcutView()
        let secondShortcutView = MASShortcutView()
        var recordingChanges = [Bool]()
        let notificationObserver = NotificationCenter.default.addObserver(
            forName: .shortcutRecording,
            object: nil,
            queue: nil
        ) { notification in
            recordingChanges.append(notification.object as! Bool)
        }
        defer {
            NotificationCenter.default.removeObserver(notificationObserver)
        }

        observer.recordingChanged(for: firstShortcutView, isRecording: true)
        XCTAssertEqual(recordingChanges, [true])

        observer.recordingChanged(for: secondShortcutView, isRecording: true)
        XCTAssertEqual(recordingChanges, [true])

        observer.recordingChanged(for: firstShortcutView, isRecording: false)
        XCTAssertEqual(recordingChanges, [true])

        observer.recordingChanged(for: secondShortcutView, isRecording: false)
        XCTAssertEqual(recordingChanges, [true, false])
    }

    func testUnobservingARecordingViewEndsRecording() {
        let observer = ShortcutRecordingObserver()
        let recordingView = MASShortcutView()
        let idleView = MASShortcutView()
        var recordingChanges = [Bool]()
        let notificationObserver = NotificationCenter.default.addObserver(
            forName: .shortcutRecording,
            object: nil,
            queue: nil
        ) { notification in
            recordingChanges.append(notification.object as! Bool)
        }
        defer {
            NotificationCenter.default.removeObserver(notificationObserver)
        }

        observer.observe([recordingView, idleView])
        observer.recordingChanged(for: recordingView, isRecording: true)
        XCTAssertEqual(recordingChanges, [true])

        observer.unobserve(idleView)
        XCTAssertEqual(recordingChanges, [true])

        observer.unobserve(recordingView)
        XCTAssertEqual(recordingChanges, [true, false])

        observer.unobserve(recordingView)
        XCTAssertEqual(recordingChanges, [true, false])
    }

}
