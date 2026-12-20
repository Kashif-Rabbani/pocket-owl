// SPDX-License-Identifier: GPL-3.0-or-later
import Carbon.HIToolbox
import NookCore
import XCTest
@testable import ClipboardKit

@MainActor
final class ClipboardSettingsTests: ClipboardTestCase {
    func testDefaults() {
        XCTAssertEqual(settings.maxItems, 500)
        XCTAssertEqual(settings.retentionDays, 30)
        XCTAssertEqual(settings.sequenceTimeout, 60)
        XCTAssertTrue(settings.updateHistoryAfterAction)
        XCTAssertEqual(settings.disabledApps, ["com.apple.keychainaccess", "com.apple.Passwords"])
        XCTAssertEqual(settings.hotkey, Shortcut(keyCode: kVK_Space, modifierFlags: [.shift, .command]))
        XCTAssertEqual(settings.hotkey?.displayString, "⇧⌘Space")
        XCTAssertNil(settings.sequenceHotkey)
    }

    func testTamperedValuesAreSanitized() {
        defaults.set(-5, forKey: "clipboard.maxItems")
        defaults.set(1_000_000, forKey: "clipboard.retentionDays")
        defaults.set("x", forKey: "clipboard.sequenceTimeout")
        defaults.set([1, "com.example.app", 2], forKey: "clipboard.disabledApps")
        XCTAssertEqual(settings.maxItems, 10)
        XCTAssertEqual(settings.retentionDays, 3650)
        XCTAssertEqual(settings.sequenceTimeout, 60)
        XCTAssertEqual(settings.disabledApps, ["com.example.app"])
    }

    func testSeedHotkeyWritesDefaultOnceAndKeepsUserChoice() {
        XCTAssertNil(defaults.dictionary(forKey: "clipboard.hotkey"))
        settings.seedHotkeyDefaults()
        XCTAssertEqual(Shortcut(dictionary: defaults.dictionary(forKey: "clipboard.hotkey")), ClipboardSettings.defaultHotkey)
        let custom = Shortcut(keyCode: kVK_ANSI_V, modifierFlags: [.option, .command])
        settings.hotkey = custom
        settings.seedHotkeyDefaults()
        XCTAssertEqual(settings.hotkey, custom)
        settings.hotkey = nil
        settings.seedHotkeyDefaults()
        XCTAssertNil(settings.hotkey, "a cleared hotkey stays cleared")
    }
}
