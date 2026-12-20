// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Light or dark for Pocket Owl's popover and Settings window.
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
    /// Off: a menu-bar-only app (no Dock icon, no app menu).
    public static let showInDock = SettingKey<Bool>.bool("appearance.showInDock", default: false)
}

@MainActor
public enum Appearance {
    /// The stored theme, for the popover and Settings window only. Never set on NSApp: the
    /// menu-bar icons must follow the menu bar, not the theme.
    public static func current(_ store: Settings = .shared) -> NSAppearance? {
        store[AppearanceKeys.theme].appearance
    }

    /// Dock icon and app menu on or off, from the stored setting.
    public static func applyDockPolicy(_ store: Settings = .shared) {
        NSApp.setActivationPolicy(store[AppearanceKeys.showInDock] ? .regular : .accessory)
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
