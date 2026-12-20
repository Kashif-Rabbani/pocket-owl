// SPDX-License-Identifier: GPL-3.0-or-later
import Carbon.HIToolbox
import XCTest
@testable import OwlCore

final class SettingsTests: XCTestCase {
    enum Mode: String { case one, two }

    var suiteName: String!
    var defaults: UserDefaults!
    var settings: Settings!

    override func setUp() {
        suiteName = "pocketowl-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        settings = Settings(defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testIntClampsAndRejectsWrongTypes() {
        let key = SettingKey<Int>.int("grace", default: 10, range: 0...60)
        XCTAssertEqual(settings[key], 10)
        defaults.set(500, forKey: "grace")
        XCTAssertEqual(settings[key], 60)
        defaults.set(-5, forKey: "grace")
        XCTAssertEqual(settings[key], 0)
        defaults.set(Double.infinity, forKey: "grace")
        XCTAssertEqual(settings[key], 10)
        defaults.set(1e300, forKey: "grace")
        XCTAssertEqual(settings[key], 60)
        defaults.set(Double.nan, forKey: "grace")
        XCTAssertEqual(settings[key], 10)
        defaults.set("30", forKey: "grace")
        XCTAssertEqual(settings[key], 10)
        settings[key] = 1000
        XCTAssertEqual(defaults.integer(forKey: "grace"), 60)
        settings[key] = 25
        XCTAssertEqual(settings[key], 25)
    }

    func testDoubleClampsAndRejectsNaN() {
        let key = SettingKey<Double>.double("interval", default: 30, range: 5...300)
        defaults.set(1.0, forKey: "interval")
        XCTAssertEqual(settings[key], 5)
        defaults.set(Double.nan, forKey: "interval")
        XCTAssertEqual(settings[key], 30)
        defaults.set(1e9, forKey: "interval")
        XCTAssertEqual(settings[key], 300)
    }

    func testEnumFallsBackOnUnknownRaw() {
        let key = SettingKey<Mode>.enumeration("mode", default: .one)
        defaults.set("three", forKey: "mode")
        XCTAssertEqual(settings[key], .one)
        settings[key] = .two
        XCTAssertEqual(defaults.string(forKey: "mode"), "two")
        XCTAssertEqual(settings[key], .two)
    }

    func testBoolStringAndArray() {
        let flag = SettingKey<Bool>.bool("flag", default: true)
        defaults.set("yes", forKey: "flag")
        XCTAssertTrue(settings[flag])
        settings[flag] = false
        XCTAssertFalse(settings[flag])

        let name = SettingKey<String>.string("name", default: "x", maxLength: 3)
        defaults.set("toolong", forKey: "name")
        XCTAssertEqual(settings[name], "x")

        let apps = SettingKey<[String]>.strings("apps", default: ["a"], maxCount: 2)
        defaults.set(["b", 7, "c", "d"], forKey: "apps")
        XCTAssertEqual(settings[apps], ["b", "c"])
        defaults.set("notarray", forKey: "apps")
        XCTAssertEqual(settings[apps], ["a"])
    }

    func testShortcutKey() {
        let def = Shortcut(keyCode: kVK_Space, modifierFlags: [.shift, .command])
        let key = SettingKey<Shortcut?>.shortcut("hotkey", default: def)
        XCTAssertEqual(settings[key], def)
        let custom = Shortcut(keyCode: kVK_ANSI_V, modifierFlags: [.option, .command])
        settings[key] = custom
        XCTAssertEqual(settings[key], custom)
        XCTAssertEqual(Shortcut(dictionary: defaults.dictionary(forKey: "hotkey")), custom)
        settings[key] = nil // cleared by the user, distinct from "unset"
        XCTAssertNil(settings[key])
        defaults.set(["keyCode": "bad"], forKey: "hotkey")
        XCTAssertEqual(settings[key], def)
        settings.reset(key)
        XCTAssertEqual(settings[key], def)
    }
}

final class SettingsPaneIDTests: XCTestCase {

    func testFivePanesInOrderWithTitlesAndSymbols() {
        XCTAssertEqual(SettingsPaneID.allCases.map(\.title), ["General", "Keep Awake", "Clipboard", "Windows", "About"])
        XCTAssertEqual(SettingsPaneID.allCases.map(\.symbol),
                       ["gearshape", "cup.and.saucer", "doc.on.clipboard", "rectangle.split.2x2", "info.circle"])
        XCTAssertEqual(SettingsPaneID.windows.subtitle, "Arrange windows with the keyboard or by dragging.")
        for pane in SettingsPaneID.allCases {
            XCTAssertNotNil(NSImage(systemSymbolName: pane.symbol, accessibilityDescription: nil), pane.symbol)
            XCTAssertFalse(pane.subtitle.isEmpty)
        }
    }

    func testTabNamesMapToPanes() {
        for pane in SettingsPaneID.allCases {
            XCTAssertEqual(SettingsPaneID(tab: pane.title), pane)
            XCTAssertEqual(SettingsPaneID(tab: pane.rawValue), pane)
        }
        for legacy in ["Shortcuts", "Snap Areas", "Behavior", "Window Settings"] {
            XCTAssertEqual(SettingsPaneID(tab: legacy), .windows, legacy)
        }
        XCTAssertNil(SettingsPaneID(tab: "Nope"))
        XCTAssertNil(SettingsPaneID(tab: ""))
    }

    func testSettingsSearch() {
        XCTAssertEqual(SettingsPaneID.general.searchMatch(""), "", "empty query shows every pane")
        XCTAssertEqual(SettingsPaneID.general.searchMatch("  "), "")
        XCTAssertEqual(SettingsPaneID.clipboard.searchMatch("clip"), "", "title match needs no caption")
        XCTAssertEqual(SettingsPaneID.general.searchMatch("dark"), "Dark mode")
        XCTAssertEqual(SettingsPaneID.keepAwake.searchMatch("BATTERY"), "Stop when battery is at")
        XCTAssertNil(SettingsPaneID.about.searchMatch("battery"))
        XCTAssertEqual(SettingsPaneID.allCases.filter { $0.searchMatch("zzzz") != nil }, [])
        for pane in SettingsPaneID.allCases { XCTAssertFalse(pane.keywords.isEmpty) }
    }
}
