// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox

/// A key combination. Stored in defaults as `{keyCode, modifierFlags}` (the MASShortcut format).
public struct Shortcut: Hashable, Sendable {
    /// Modifiers a shortcut may carry. Others (caps lock, fn, numeric pad) are dropped.
    public static let relevantModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    public let keyCode: Int
    public let modifierFlags: NSEvent.ModifierFlags

    public init(keyCode: Int, modifierFlags: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        self.modifierFlags = modifierFlags.intersection(Self.relevantModifiers)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(keyCode)
        hasher.combine(modifierFlags.rawValue)
    }

    // MARK: Carbon

    public var carbonKeyCode: UInt32 { UInt32(truncatingIfNeeded: keyCode) }

    public var carbonModifiers: UInt32 { Self.carbonModifiers(from: modifierFlags) }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        return carbon
    }

    public static func cocoaModifiers(fromCarbon carbon: UInt32) -> NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbon & UInt32(cmdKey) != 0 { flags.insert(.command) }
        if carbon & UInt32(optionKey) != 0 { flags.insert(.option) }
        if carbon & UInt32(controlKey) != 0 { flags.insert(.control) }
        if carbon & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        return flags
    }

    // MARK: Dictionary coding

    public static let keyCodeKey = "keyCode"
    public static let modifierFlagsKey = "modifierFlags"

    public var dictionary: [String: Any] {
        [Self.keyCodeKey: keyCode, Self.modifierFlagsKey: modifierFlags.rawValue]
    }

    /// Decodes untrusted defaults data. Returns nil for missing or out-of-range values.
    public init?(dictionary: [String: Any]?) {
        guard let dictionary,
              let code = (dictionary[Self.keyCodeKey] as? NSNumber)?.intValue,
              (0...0xFFFF).contains(code),
              let rawFlags = (dictionary[Self.modifierFlagsKey] as? NSNumber)?.uintValue
        else { return nil }
        self.init(keyCode: code, modifierFlags: NSEvent.ModifierFlags(rawValue: rawFlags))
    }

    // MARK: Display

    /// Modifier glyphs in the macOS order: ⌃⌥⇧⌘.
    public var modifierString: String {
        var s = ""
        if modifierFlags.contains(.control) { s += "⌃" }
        if modifierFlags.contains(.option) { s += "⌥" }
        if modifierFlags.contains(.shift) { s += "⇧" }
        if modifierFlags.contains(.command) { s += "⌘" }
        return s
    }

    public var keyString: String { Self.keyNames[keyCode] ?? "#\(keyCode)" }

    /// e.g. "⌥⌘←".
    public var displayString: String { modifierString + keyString }

    // ponytail: fixed US-ANSI labels; use UCKeyTranslate if a non-US layout needs correct letters.
    static let keyNames: [Int: String] = {
        var names: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
            kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
            kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
            kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
            kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
            kVK_ANSI_Z: "Z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
            kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[",
            kVK_ANSI_RightBracket: "]", kVK_ANSI_Backslash: "\\", kVK_ANSI_Semicolon: ";",
            kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".", kVK_ANSI_Slash: "/",
            kVK_ANSI_Grave: "`",
            kVK_ANSI_Keypad0: "Num0", kVK_ANSI_Keypad1: "Num1", kVK_ANSI_Keypad2: "Num2",
            kVK_ANSI_Keypad3: "Num3", kVK_ANSI_Keypad4: "Num4", kVK_ANSI_Keypad5: "Num5",
            kVK_ANSI_Keypad6: "Num6", kVK_ANSI_Keypad7: "Num7", kVK_ANSI_Keypad8: "Num8",
            kVK_ANSI_Keypad9: "Num9", kVK_ANSI_KeypadDecimal: "Num.", kVK_ANSI_KeypadMultiply: "Num*",
            kVK_ANSI_KeypadPlus: "Num+", kVK_ANSI_KeypadMinus: "Num-", kVK_ANSI_KeypadDivide: "Num/",
            kVK_ANSI_KeypadEquals: "Num=", kVK_ANSI_KeypadEnter: "⌤", kVK_ANSI_KeypadClear: "⌧",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫",
            kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_Home: "↖", kVK_End: "↘",
            kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_Help: "?⃝",
        ]
        let fKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                     kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        for (i, code) in fKeys.enumerated() { names[code] = "F\(i + 1)" }
        return names
    }()

    static let functionKeyCodes: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    /// A global shortcut needs a modifier, except function keys.
    public var isValidGlobalShortcut: Bool {
        !modifierFlags.isEmpty || Self.functionKeyCodes.contains(keyCode)
    }
}
