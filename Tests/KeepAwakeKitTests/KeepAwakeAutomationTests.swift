// SPDX-License-Identifier: GPL-3.0-or-later
import XCTest
@testable import KeepAwakeKit

final class KeepAwakeAutomationTests: XCTestCase {
    typealias C = KeepAwakeAutomationCondition
    typealias S = KeepAwakeAutomationSupport

    func testAnyAllMatrix() {
        let all: Set<C> = [.externalDisplay, .power, .runningApps]
        // (matching, enabled, requireAll) -> satisfied
        let cases: [(Set<C>, Set<C>, Bool, Bool)] = [
            ([], all, false, false),
            ([], all, true, false),
            ([.power], all, false, true),
            ([.power], all, true, false),
            ([.power, .runningApps], all, true, false),
            (all, all, true, true),
            (all, all, false, true),
            ([.power], [.power], true, true),
            ([.externalDisplay], [.externalDisplay, .power], false, true),
            ([.externalDisplay], [.externalDisplay, .power], true, false),
        ]
        for (matching, enabled, requireAll, expected) in cases {
            XCTAssertEqual(S.conditionsSatisfied(matching: matching, enabled: enabled, requireAll: requireAll),
                           expected, "\(matching) of \(enabled) all=\(requireAll)")
        }
    }

    func testActionStartsStopsAndLeavesManualSessionsAlone() {
        XCTAssertEqual(S.action(featureAvailable: true, matchingConditions: [.power], enabledConditions: [.power],
                                sessionActive: false, automaticSessionActive: false), .activate)
        XCTAssertEqual(S.action(featureAvailable: true, matchingConditions: [.power], enabledConditions: [.power],
                                sessionActive: true, automaticSessionActive: true), .none)
        XCTAssertEqual(S.action(featureAvailable: true, matchingConditions: [], enabledConditions: [.power],
                                sessionActive: true, automaticSessionActive: true), .deactivate)
        // A manual session is never ended by a missing condition.
        XCTAssertEqual(S.action(featureAvailable: true, matchingConditions: [], enabledConditions: [.power],
                                sessionActive: true, automaticSessionActive: false), .none)
        // All mode: one of two conditions is not enough to start.
        XCTAssertEqual(S.action(featureAvailable: true, matchingConditions: [.power],
                                enabledConditions: [.power, .externalDisplay], requireAll: true,
                                sessionActive: false, automaticSessionActive: false), .none)
    }

    func testEnabledAndMatchingConditions() {
        XCTAssertEqual(S.enabledConditions(externalDisplayEnabled: true, powerEnabled: false,
                                           runningAppsEnabled: true, hasSelectedApps: false), [.externalDisplay])
        XCTAssertEqual(S.matchingConditions(externalDisplayEnabled: true, externalDisplayConnected: true,
                                            powerEnabled: true, connectedToPower: false,
                                            runningAppsEnabled: false, selectedAppsRunning: true), [.externalDisplay])
        XCTAssertTrue(S.selectedAppsAreRunning(selectedBundleIDs: ["a.b"], runningBundleIDs: ["x", "a.b"]))
        XCTAssertFalse(S.selectedAppsAreRunning(selectedBundleIDs: [], runningBundleIDs: ["a.b"]))
        XCTAssertTrue(S.hasExternalDisplay(builtInFlags: [true, false]))
        XCTAssertFalse(S.hasExternalDisplay(builtInFlags: [true]))
    }

    func testPowerDisconnectGrace() {
        var grace = KeepAwakePowerDisconnectGrace()
        let t0 = ContinuousClock.now
        // Unplug while it was on power: deadline = now + delay.
        let deadline = grace.deadline(powerEnabled: true, wasOnPower: true, onPower: false, delaySeconds: 10, now: t0)
        XCTAssertEqual(deadline, t0 + .seconds(10))
        // Still unplugged 5 s later: the same deadline holds.
        XCTAssertEqual(grace.deadline(powerEnabled: true, wasOnPower: false, onPower: false, delaySeconds: 10,
                                      now: t0 + .seconds(5)), t0 + .seconds(10))
        // Past the deadline: no grace left.
        XCTAssertNil(grace.deadline(powerEnabled: true, wasOnPower: false, onPower: false, delaySeconds: 10,
                                    now: t0 + .seconds(11)))
        // Reconnect clears it.
        var g2 = KeepAwakePowerDisconnectGrace()
        _ = g2.deadline(powerEnabled: true, wasOnPower: true, onPower: false, delaySeconds: 10, now: t0)
        XCTAssertNil(g2.deadline(powerEnabled: true, wasOnPower: false, onPower: true, delaySeconds: 10, now: t0))
        XCTAssertNil(g2.deadline(powerEnabled: true, wasOnPower: false, onPower: false, delaySeconds: 10, now: t0),
                     "a reconnect forgets the earlier unplug")
        // Zero delay or rule off: never a grace period.
        var g3 = KeepAwakePowerDisconnectGrace()
        XCTAssertNil(g3.deadline(powerEnabled: true, wasOnPower: true, onPower: false, delaySeconds: 0, now: t0))
        XCTAssertNil(g3.deadline(powerEnabled: false, wasOnPower: true, onPower: false, delaySeconds: 30, now: t0))
    }

    func testScreenLockParse() {
        XCTAssertTrue(S.isScreenLocked(sessionDictionary: ["CGSSessionScreenIsLocked": true]))
        XCTAssertTrue(S.isScreenLocked(sessionDictionary: ["CGSSessionScreenIsLocked": NSNumber(value: 1)]))
        XCTAssertFalse(S.isScreenLocked(sessionDictionary: ["CGSSessionScreenIsLocked": false]))
        XCTAssertFalse(S.isScreenLocked(sessionDictionary: ["CGSSessionScreenIsLocked": "yes"]))
        XCTAssertFalse(S.isScreenLocked(sessionDictionary: [:]))
        XCTAssertFalse(S.isScreenLocked(sessionDictionary: nil))
    }

    func testPowerRuleFollowsOnlyOpenEndedManualSessionsThatSawPower() {
        XCTAssertTrue(S.powerRuleFollowsSession(sessionActive: true, automatic: false, openEnded: true,
                                                sawPower: true, powerRuleEnabled: true))
        XCTAssertFalse(S.powerRuleFollowsSession(sessionActive: true, automatic: false, openEnded: false,
                                                 sawPower: true, powerRuleEnabled: true))
        XCTAssertFalse(S.powerRuleFollowsSession(sessionActive: true, automatic: false, openEnded: true,
                                                 sawPower: false, powerRuleEnabled: true))
    }

    func testLidSleepAllowedNeedsBatteryOrNoDisplayAndNoLidAssertion() {
        XCTAssertTrue(S.lidSleepIsAllowed(systemAllowsSleep: true, externalDisplayConnected: nil,
                                          connectedToPower: false, assertions: []))
        XCTAssertFalse(S.lidSleepIsAllowed(systemAllowsSleep: true, externalDisplayConnected: true,
                                           connectedToPower: true, assertions: []))
        XCTAssertFalse(S.lidSleepIsAllowed(systemAllowsSleep: true, externalDisplayConnected: false,
                                           connectedToPower: true,
                                           assertions: [["AssertType": "PreventSystemSleep", "AppliesOnLidClose": true,
                                                         "AssertLevel": 255]]))
        XCTAssertFalse(S.lidSleepIsAllowed(systemAllowsSleep: false, externalDisplayConnected: false,
                                           connectedToPower: false, assertions: []))
    }
}
