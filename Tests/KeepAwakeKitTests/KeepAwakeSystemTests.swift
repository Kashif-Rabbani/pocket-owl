// SPDX-License-Identifier: GPL-3.0-or-later
// Battery cutoff, battery parsing, pointer nudge bounds, settings sanitizers, icon.
import XCTest
import OwlCore
@testable import KeepAwakeKit

final class KeepAwakeSystemTests: XCTestCase {
    // MARK: Battery

    private func battery(_ percent: Int, onBattery: Bool) -> BatteryInfo {
        BatteryInfo(percent: percent, isCharging: false, isOnBattery: onBattery, isOnExternalPower: !onBattery)
    }

    func testBatteryCutoff() {
        XCTAssertEqual(Battery.protectionPercent(limit: 10, battery: battery(10, onBattery: true)), 10)
        XCTAssertEqual(Battery.protectionPercent(limit: 10, battery: battery(4, onBattery: true)), 4)
        XCTAssertNil(Battery.protectionPercent(limit: 10, battery: battery(11, onBattery: true)))
        XCTAssertNil(Battery.protectionPercent(limit: 10, battery: battery(4, onBattery: false)), "plugged in")
        XCTAssertNil(Battery.protectionPercent(limit: 0, battery: battery(1, onBattery: true)), "cutoff off")
        XCTAssertNil(Battery.protectionPercent(limit: 20, battery: nil), "no battery")
    }

    func testBatteryDescriptionParsing() {
        let info = Battery.info(fromDescription: ["Current Capacity": 45, "Max Capacity": 90,
                                                  "Power Source State": "Battery Power", "Is Charging": false])
        XCTAssertEqual(info, BatteryInfo(percent: 50, isCharging: false, isOnBattery: true, isOnExternalPower: false))
        let ac = Battery.info(fromDescription: ["Current Capacity": 250, "Max Capacity": 100,
                                                "Power Source State": "AC Power", "Is Charging": true])
        XCTAssertEqual(ac, BatteryInfo(percent: 100, isCharging: true, isOnBattery: false, isOnExternalPower: true))
        let unknown = Battery.info(fromDescription: [:])
        XCTAssertFalse(unknown.isOnBattery)
        XCTAssertFalse(unknown.isOnExternalPower)
    }

    // MARK: Pointer nudge

    func testJiggleTargetStaysInsideDisplay() {
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let safe = bounds.insetBy(dx: 2, dy: 2)
        let points = [CGPoint(x: 700, y: 400), CGPoint(x: 0, y: 0), CGPoint(x: 1440, y: 900),
                      CGPoint(x: 1438, y: 450), CGPoint(x: -50, y: 2000), CGPoint(x: 1437.5, y: 2)]
        for point in points {
            let target = KeepAwakeManager.mouseJiggleTarget(from: point, displayBounds: bounds)
            XCTAssertNotNil(target, "\(point)")
            guard let target else { continue }
            XCTAssertTrue(safe.contains(target) || (target.x == safe.maxX || target.y == safe.maxY), "\(point) -> \(target)")
            XCTAssertGreaterThanOrEqual(target.x, safe.minX)
            XCTAssertLessThanOrEqual(target.x, safe.maxX)
            XCTAssertGreaterThanOrEqual(target.y, safe.minY)
            XCTAssertLessThanOrEqual(target.y, safe.maxY)
        }
        XCTAssertEqual(KeepAwakeManager.mouseJiggleTarget(from: CGPoint(x: 700, y: 400), displayBounds: bounds),
                       CGPoint(x: 701, y: 400))
        XCTAssertEqual(KeepAwakeManager.mouseJiggleTarget(from: CGPoint(x: 1440, y: 400), displayBounds: bounds),
                       CGPoint(x: 1437, y: 400), "at the right edge it moves left")
        // Secondary display with negative origin.
        let left = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
        let target = KeepAwakeManager.mouseJiggleTarget(from: CGPoint(x: -1, y: -200), displayBounds: left)!
        XCTAssertTrue(left.insetBy(dx: 2, dy: 2).contains(target) || target.x == left.maxX - 2)
        // A display too small to move within.
        XCTAssertNil(KeepAwakeManager.mouseJiggleTarget(from: .zero, displayBounds: CGRect(x: 0, y: 0, width: 4, height: 4)))
    }

    // MARK: Screen lock hint

    func testScreenLockNotificationIsOnlyAHint() {
        let (prefs, _) = makePrefs()
        // Runner never starts a process; every tool reports failure.
        let lid = ClamshellSudoers(runner: { _, _, _ in (1, "") }, uid: 501, activateApp: {})
        var sessionLocked = false
        let manager = KeepAwakeManager(prefs: prefs, lidControl: lid, readScreenLocked: { sessionLocked })

        // A spoofed "locked" notification while the session says unlocked changes nothing.
        manager.screenLockHintReceived()
        XCTAssertFalse(manager.screenLocked)

        // Real lock: the session dictionary agrees, so the state follows it.
        sessionLocked = true
        manager.screenLockHintReceived()
        XCTAssertTrue(manager.screenLocked)

        // A spoofed "unlocked" notification while still locked keeps it locked.
        manager.screenLockHintReceived()
        XCTAssertTrue(manager.screenLocked)

        sessionLocked = false
        manager.screenLockHintReceived()
        XCTAssertFalse(manager.screenLocked)
    }

    // MARK: Settings sanitizers

    private func makePrefs() -> (KeepAwakeSettings, UserDefaults) {
        let name = "pocketowl.keepawake.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return (KeepAwakeSettings(store: Settings(defaults: defaults)), defaults)
    }

    func testDefaults() {
        let (prefs, _) = makePrefs()
        XCTAssertEqual(prefs[KeepAwakeKeys.duration], 60)
        XCTAssertEqual(prefs[KeepAwakeKeys.activeIcon], .owl)
        XCTAssertEqual(prefs[KeepAwakeKeys.iconTint], .orange)
        XCTAssertEqual(prefs[KeepAwakeKeys.batteryCutoff], 10)
        XCTAssertEqual(prefs[KeepAwakeKeys.jiggleInterval], 5)
        XCTAssertEqual(prefs[KeepAwakeKeys.powerGrace], 0)
        XCTAssertFalse(prefs[KeepAwakeKeys.lidClosed])
        XCTAssertNil(prefs[KeepAwakeKeys.hotkey])
        XCTAssertNil(prefs[KeepAwakeKeys.savedSession])
    }

    func testTamperedValuesFallBack() {
        let (prefs, defaults) = makePrefs()
        defaults.set(45, forKey: KeepAwakeKeys.duration.name)
        defaults.set(7, forKey: KeepAwakeKeys.batteryCutoff.name)
        defaults.set(61, forKey: KeepAwakeKeys.powerGrace.name)
        defaults.set(3, forKey: KeepAwakeKeys.jiggleInterval.name)
        defaults.set("rocket", forKey: KeepAwakeKeys.activeIcon.name)
        defaults.set("chartreuse", forKey: KeepAwakeKeys.iconTint.name)
        defaults.set("string", forKey: KeepAwakeKeys.lidClosed.name)
        defaults.set(-1e308, forKey: KeepAwakeKeys.untilTime.name)
        XCTAssertEqual(prefs[KeepAwakeKeys.duration], 60)
        XCTAssertEqual(prefs[KeepAwakeKeys.batteryCutoff], 10)
        XCTAssertEqual(prefs[KeepAwakeKeys.powerGrace], 0)
        XCTAssertEqual(prefs[KeepAwakeKeys.jiggleInterval], 5)
        XCTAssertEqual(prefs[KeepAwakeKeys.activeIcon], .owl)
        XCTAssertEqual(prefs[KeepAwakeKeys.iconTint], .orange)
        XCTAssertFalse(prefs[KeepAwakeKeys.lidClosed])
        XCTAssertEqual(prefs[KeepAwakeKeys.untilTime], 0)

        defaults.set(25, forKey: KeepAwakeKeys.powerGrace.name)
        defaults.set(480, forKey: KeepAwakeKeys.duration.name)
        defaults.set(0, forKey: KeepAwakeKeys.batteryCutoff.name)
        XCTAssertEqual(prefs[KeepAwakeKeys.powerGrace], 25)
        XCTAssertEqual(prefs[KeepAwakeKeys.duration], 480)
        XCTAssertEqual(prefs[KeepAwakeKeys.batteryCutoff], 0)
    }

    func testWritesOutsideAllowedSetsAreReplaced() {
        let (prefs, defaults) = makePrefs()
        prefs[KeepAwakeKeys.duration] = 999
        XCTAssertEqual(defaults.integer(forKey: KeepAwakeKeys.duration.name), 60)
        prefs[KeepAwakeKeys.batteryCutoff] = 15
        XCTAssertEqual(prefs[KeepAwakeKeys.batteryCutoff], 15)
    }

    func testBundleIDSanitizer() {
        let (prefs, defaults) = makePrefs()
        defaults.set(["com.apple.Safari", "com.apple.Safari", "bad id; rm", "", 42, "org.example-app_x",
                      String(repeating: "a", count: 300)],
                     forKey: KeepAwakeKeys.runningAppBundleIDs.name)
        XCTAssertEqual(prefs[KeepAwakeKeys.runningAppBundleIDs], ["com.apple.Safari", "org.example-app_x"])
        let many = (0..<80).map { "com.example.app\($0)" }
        XCTAssertEqual(KeepAwakeKeys.sanitizedBundleIDs(many).count, KeepAwakeKeys.maxBundleIDs)
    }

    func testSavedSessionRoundTripAndTamper() {
        let (prefs, defaults) = makePrefs()
        prefs[KeepAwakeKeys.savedSession] = SavedKeepAwakeSession(end: 900_000_000, minutes: 120)
        XCTAssertEqual(prefs[KeepAwakeKeys.savedSession], SavedKeepAwakeSession(end: 900_000_000, minutes: 120))
        prefs[KeepAwakeKeys.savedSession] = nil
        XCTAssertNil(defaults.object(forKey: KeepAwakeKeys.savedSession.name))
        defaults.set(["end": -5.0], forKey: KeepAwakeKeys.savedSession.name)
        XCTAssertNil(prefs[KeepAwakeKeys.savedSession])
        defaults.set(["end": 0.0, "minutes": 33], forKey: KeepAwakeKeys.savedSession.name)
        XCTAssertEqual(prefs[KeepAwakeKeys.savedSession], SavedKeepAwakeSession(end: 0, minutes: nil))
        defaults.set("garbage", forKey: KeepAwakeKeys.savedSession.name)
        XCTAssertNil(prefs[KeepAwakeKeys.savedSession])
    }

    // MARK: Menu-bar icon

    @MainActor
    func testActiveIconIsNilBeforeStart() {
        XCTAssertNil(KeepAwakeFeature.shared.activeIcon)
    }

    @MainActor
    func testMenuBarIconNilWhenIdleTintedWhenActive() {
        XCTAssertNil(KeepAwakeFeature.menuBarIcon(active: false, icon: .coffee, tint: .green))
        for icon in KeepAwakeActiveIcon.allCases {
            XCTAssertTrue((icon.symbol == nil) != (icon.glyphStyle == nil), "exactly one source: \(icon)")
            if let symbol = icon.symbol {
                XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
            }
            let tinted = KeepAwakeFeature.menuBarIcon(active: true, icon: icon, tint: .green)
            XCTAssertNotNil(tinted)
            XCTAssertEqual(tinted?.isTemplate, false, "a colored icon must not be a template")
            XCTAssertEqual(tinted?.accessibilityDescription, "Keep Awake on: \(icon.title)")
        }
        let plain = KeepAwakeFeature.menuBarIcon(active: true, icon: .moon, tint: .none)
        XCTAssertEqual(plain?.isTemplate, true, "No color follows the menu bar")
        XCTAssertNil(KeepAwakeIconTint.none.color)
        XCTAssertEqual(KeepAwakeIconTint.allCases.count, 6)
        XCTAssertEqual(KeepAwakeActiveIcon.allCases.compactMap(\.symbol),
                       ["cup.and.saucer.fill", "eye.fill", "moon.fill", "lightbulb.fill"])
        XCTAssertEqual(KeepAwakeActiveIcon.allCases.compactMap(\.glyphStyle), OwlGlyph.Style.allCases)
        let mark = KeepAwakeFeature.menuBarIcon(active: true, icon: .owl, tint: .orange)
        XCTAssertEqual(mark?.size, NSSize(width: 18, height: 18), "same size as the idle mark")
        XCTAssertEqual(KeepAwakeFeature.menuBarIcon(active: true, icon: .owlOutline, tint: .none)?.isTemplate, true)
    }

    @MainActor
    func testLidCaptionStates() {
        XCTAssertEqual(KeepAwakePanel.lidCaption(inProgress: false, failed: false, active: false, preferred: false,
                                                 passwordless: true), "Ready. Toggles without a password")
        XCTAssertEqual(KeepAwakePanel.lidCaption(inProgress: false, failed: false, active: false, preferred: false,
                                                 passwordless: false), "Will ask for the administrator password once")
        XCTAssertEqual(KeepAwakePanel.lidCaption(inProgress: true, failed: false, active: false, preferred: true,
                                                 passwordless: false), "Configuring…")
        XCTAssertEqual(KeepAwakePanel.lidCaption(inProgress: false, failed: false, active: true, preferred: true,
                                                 passwordless: true), "Sleep fully disabled. Mind the power")
    }
}
