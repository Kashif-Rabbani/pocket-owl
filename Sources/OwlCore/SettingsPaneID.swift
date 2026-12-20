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
