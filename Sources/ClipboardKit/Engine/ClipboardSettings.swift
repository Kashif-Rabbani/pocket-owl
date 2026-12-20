// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox
import NookCore

/// Clipboard settings over an injectable `Settings`. Every value is sanitized on read.
public final class ClipboardSettings: @unchecked Sendable {
    public static let defaultDisabledApps = ["com.apple.keychainaccess", "com.apple.Passwords"]
    public static let defaultHotkey = Shortcut(keyCode: kVK_Space, modifierFlags: [.shift, .command])

    public static let hotkeyKey = SettingKey<Shortcut?>.shortcut("clipboard.hotkey", default: defaultHotkey)
    public static let sequenceHotkeyKey = SettingKey<Shortcut?>.shortcut("clipboard.sequenceHotkey", default: nil)
    public static let maxItemsKey = SettingKey<Int>.int("clipboard.maxItems", default: 500, range: 10...5000)
    public static let retentionDaysKey = SettingKey<Int>.int("clipboard.retentionDays", default: 30, range: 1...3650)
    public static let disabledAppsKey = SettingKey<[String]>.strings("clipboard.disabledApps", default: defaultDisabledApps,
                                                                    maxCount: 200)
    public static let updateHistoryAfterActionKey = SettingKey<Bool>.bool("clipboard.updateHistoryAfterAction", default: true)
    public static let sequenceTimeoutKey = SettingKey<Int>.int("clipboard.sequenceTimeout", default: 60, range: 5...3600)

    public let settings: Settings

    public init(settings: Settings = .shared) {
        self.settings = settings
    }

    public var maxItems: Int {
        get { settings[Self.maxItemsKey] }
        set { settings[Self.maxItemsKey] = newValue }
    }

    public var retentionDays: Int {
        get { settings[Self.retentionDaysKey] }
        set { settings[Self.retentionDaysKey] = newValue }
    }

    public var disabledApps: [String] {
        get { settings[Self.disabledAppsKey] }
        set { settings[Self.disabledAppsKey] = newValue }
    }

    public var updateHistoryAfterAction: Bool {
        get { settings[Self.updateHistoryAfterActionKey] }
        set { settings[Self.updateHistoryAfterActionKey] = newValue }
    }

    public var sequenceTimeout: TimeInterval {
        get { TimeInterval(settings[Self.sequenceTimeoutKey]) }
        set { settings[Self.sequenceTimeoutKey] = Int(newValue) }
    }

    public var hotkey: Shortcut? {
        get { settings[Self.hotkeyKey] }
        set { settings[Self.hotkeyKey] = newValue }
    }

    public var sequenceHotkey: Shortcut? {
        get { settings[Self.sequenceHotkeyKey] }
        set { settings[Self.sequenceHotkeyKey] = newValue }
    }

    /// `HotKeyCenter.bind` reads the raw defaults dict, so a missing value must hold the default.
    public func seedHotkeyDefaults() {
        if settings.defaults.object(forKey: Self.hotkeyKey.name) == nil { hotkey = Self.defaultHotkey }
    }
}
