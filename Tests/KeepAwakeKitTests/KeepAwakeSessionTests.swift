// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import KeepAwakeKit

final class KeepAwakeSessionTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func testStartingAndIndefinite() {
        XCTAssertEqual(KeepAwakeSession.starting(minutes: 60, now: now).end, now.addingTimeInterval(3600))
        XCTAssertNil(KeepAwakeSession.starting(minutes: 0, now: now).end)
    }

    func testExtendAddsFromLaterOfEndAndNow() {
        let session = KeepAwakeSession.starting(minutes: 60, now: now)
        XCTAssertEqual(session.extended(minutes: 15, now: now).end, now.addingTimeInterval(75 * 60))
        XCTAssertEqual(session.extended(minutes: 15, now: now).minutes, 60)
        // An end already passed extends from now.
        let later = now.addingTimeInterval(2 * 3600)
        XCTAssertEqual(session.extended(minutes: 30, now: later).end, later.addingTimeInterval(30 * 60))
        // Indefinite sessions have nothing to extend.
        let forever = KeepAwakeSession.starting(minutes: 0, now: now)
        XCTAssertEqual(forever.extended(minutes: 60, now: now), forever)
    }

    func testCountdownText() {
        XCTAssertEqual(KeepAwakeSession.countdownText(remaining: 7193), "1:59:53")
        XCTAssertEqual(KeepAwakeSession.countdownText(remaining: 3492), "58:12")
        XCTAssertEqual(KeepAwakeSession.countdownText(remaining: 59.2), "1:00")
        XCTAssertEqual(KeepAwakeSession.countdownText(remaining: -5), "0:00")
        XCTAssertEqual(KeepAwakeSession.countdownText(remaining: .nan), "0:00")
        let session = KeepAwakeSession.starting(minutes: 120, now: now)
        XCTAssertEqual(session.countdownText(now: now.addingTimeInterval(7)), "1:59:53")
        XCTAssertNil(KeepAwakeSession.starting(minutes: 0, now: now).countdownText(now: now))
    }

    func testChipToggleRule() {
        let oneHour = KeepAwakeSession.Chip.minutes(60)
        XCTAssertEqual(KeepAwakeSession.action(tapped: oneHour, selected: nil), .start(oneHour))
        XCTAssertEqual(KeepAwakeSession.action(tapped: oneHour, selected: oneHour), .stop)
        XCTAssertEqual(KeepAwakeSession.action(tapped: oneHour, selected: .minutes(30)), .start(oneHour))
        XCTAssertEqual(KeepAwakeSession.action(tapped: .until, selected: .until), .stop)
        XCTAssertEqual(KeepAwakeSession.action(tapped: .minutes(0), selected: .until), .start(.minutes(0)))
    }

    func testSelectedChip() {
        XCTAssertNil(KeepAwakeSession.selectedChip(isActive: false, automatic: false, minutes: 60, hasEnd: true))
        XCTAssertNil(KeepAwakeSession.selectedChip(isActive: true, automatic: true, minutes: nil, hasEnd: false))
        XCTAssertEqual(KeepAwakeSession.selectedChip(isActive: true, automatic: false, minutes: 60, hasEnd: true),
                       .minutes(60))
        XCTAssertEqual(KeepAwakeSession.selectedChip(isActive: true, automatic: false, minutes: 0, hasEnd: false),
                       .minutes(0))
        XCTAssertEqual(KeepAwakeSession.selectedChip(isActive: true, automatic: false, minutes: nil, hasEnd: true),
                       .until)
    }

    func testChipTitles() {
        XCTAssertEqual(KeepAwakeKeys.durations.map(KeepAwakeSession.chipTitle(minutes:)),
                       ["15m", "30m", "1h", "2h", "4h", "8h", "∞"])
    }

    func testUntilResolvesToNextOccurrence() {
        var calendar = Calendar.current
        calendar.timeZone = .current
        let base = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: now)!
        let picked9 = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: now)!
        let picked11 = calendar.date(bySettingHour: 11, minute: 0, second: 0, of: now)!
        XCTAssertEqual(KeepAwakeAutomationSupport.resolvedUntilDate(picked: picked11, now: base), picked11)
        let tomorrow = KeepAwakeAutomationSupport.resolvedUntilDate(picked: picked9, now: base)
        XCTAssertGreaterThan(tomorrow, base)
        XCTAssertEqual(calendar.component(.hour, from: tomorrow), 9)
    }
}
