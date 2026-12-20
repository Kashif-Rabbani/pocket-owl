// SPDX-License-Identifier: GPL-3.0-or-later

/// The five panes of the settings window, in sidebar order.
public enum SettingsPaneID: String, CaseIterable, Identifiable, Sendable {
    case general, keepAwake, clipboard, windows, about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .general: "General"
        case .keepAwake: "Keep Awake"
        case .clipboard: "Clipboard"
        case .windows: "Windows"
        case .about: "About"
        }
    }

    /// SF Symbol name.
    public var symbol: String {
        switch self {
        case .general: "gearshape"
        case .keepAwake: "cup.and.saucer"
        case .clipboard: "doc.on.clipboard"
        case .windows: "rectangle.split.2x2"
        case .about: "info.circle"
        }
    }

    public var subtitle: String {
        switch self {
        case .general: "Startup, menu bar and permissions."
        case .keepAwake: "Stop your Mac from sleeping."
        case .clipboard: "Everything you copy, kept and searchable."
        case .windows: "Arrange windows with the keyboard or by dragging."
        case .about: "Version and licenses."
        }
    }

    /// Sidebar group heading.
    public var group: String {
        switch self {
        case .general: "Essentials"
        case .keepAwake, .clipboard, .windows: "Features"
        case .about: "App"
        }
    }

    /// Setting names on the pane, plus a few synonyms, for the sidebar search.
    public var keywords: [String] {
        switch self {
        case .general:
            ["Launch at login", "Show in the Dock", "Theme", "Dark mode", "Light mode", "Appearance",
             "Popover background", "Translucent", "Show memory %", "RAM", "Menu bar", "Accessibility", "Permissions"]
        case .keepAwake:
            ["Toggle shortcut", "Default duration", "Keep Awake when Pocket Owl opens", "Allow the display to sleep",
             "Move pointer slightly", "Pointer interval", "Stop when battery is at", "Battery protection",
             "Keep going with the lid closed", "Closed lid", "Caffeinate", "Sleep"]
        case .clipboard:
            ["Open history", "Move used items to the top", "Keep history for", "Maximum entries", "Paste Sequentially",
             "Sequence timeout", "Disabled Applications", "Clear history", "Encryption", "Keychain", "Privacy"]
        case .windows:
            ["Keyboard shortcuts", "Left Half", "Right Half", "Maximize", "Center", "Corners", "Thirds", "More layouts",
             "Drag to screen edge", "Snap windows by dragging", "Restore window size when unsnapped",
             "What each edge does", "When you press the same shortcut again", "Gaps between windows",
             "Double-click window title bar to maximize/restore", "Green button maximizes instead of Full Screen",
             "Move window to display where cursor is", "Treat multiple displays as one", "Haptic feedback",
             "Animate the snap preview", "Blur the snap preview", "Liquid Glass", "Snap a little before the edge",
             "Mission Control", "Stage Manager", "Larger/Smaller width step", "Allow any key combination",
             "Import", "Export", "Restore Defaults"]
        case .about:
            ["Version", "Licenses", "Source code", "Notice"]
        }
    }

    /// Sidebar search: nil when the pane doesn't match `query`; "" when its title does;
    /// otherwise the first matching setting name, to show under the pane.
    public func searchMatch(_ query: String) -> String? {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return "" }
        if title.localizedCaseInsensitiveContains(q) { return "" }
        return keywords.first { $0.localizedCaseInsensitiveContains(q) }
    }

    /// Maps a tab name, including the old toolbar tab titles, to its pane.
    public init?(tab: String) {
        switch tab {
        case "Shortcuts", "Snap Areas", "Behavior", "Window Settings": self = .windows
        default:
            guard let pane = Self.allCases.first(where: { $0.title == tab || $0.rawValue == tab }) else { return nil }
            self = pane
        }
    }
}
