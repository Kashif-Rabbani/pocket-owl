// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Light or dark for Pocket Owl's own windows (popover, settings, clipboard panel).
public enum AppTheme: String, CaseIterable, Sendable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: "Match System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// What sits behind the popover's content.
public enum PanelBackground: String, CaseIterable, Sendable {
    /// Opaque window color: the same contrast on any wallpaper.
    case solid
    /// The system's see-through material.
    case translucent

    public var title: String {
        switch self {
        case .solid: "Solid"
        case .translucent: "Translucent"
        }
    }
}

public enum AppearanceKeys {
    public static let theme = SettingKey<AppTheme>.enumeration("appearance.theme", default: .system)
    public static let background = SettingKey<PanelBackground>.enumeration("appearance.background", default: .solid)
}

@MainActor
public enum Appearance {
    /// Applies the stored theme to every Pocket Owl window. Call at launch and after a change.
    public static func apply(_ store: Settings = .shared) {
        NSApp.appearance = store[AppearanceKeys.theme].appearance
    }
}

extension View {
    /// The popover's card: a light fill and a hairline edge, readable in light and dark.
    public func owlCard(cornerRadius: CGFloat = 8) -> some View {
        background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.10)))
    }
}
