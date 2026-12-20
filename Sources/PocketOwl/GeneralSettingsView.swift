// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Combine
import MemoryKit
import OwlCore
import os
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchError: String?
    @State private var axTrusted = Permissions.accessibilityTrusted
    @State private var showMemory = MemoryFeature.shared.isMenuBarItemVisible
    @AppStorage(AppearanceKeys.theme.name) private var theme = AppearanceKeys.theme.defaultValue
    @AppStorage(AppearanceKeys.background.name) private var background = AppearanceKeys.background.defaultValue
    @AppStorage(AppearanceKeys.showInDock.name) private var showInDock = AppearanceKeys.showInDock.defaultValue
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let log = Log.make("settings")

    var body: some View {
        SettingsPage {
            SettingsCard {
                SettingsToggle("Launch at login", symbol: "power",
                               subtitle: "Opens by itself every time you turn on your Mac.", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, wanted in setLaunchAtLogin(wanted) }
                if let launchError {
                    Text(launchError).font(.system(size: 11)).foregroundStyle(.red)
                }
                SettingsDivider()
                SettingsToggle("Show in the Dock", symbol: "dock.rectangle",
                               subtitle: "Adds a Dock icon and an app menu. Click the icon to open Settings.",
                               isOn: $showInDock)
                    .onChange(of: showInDock) { _, _ in
                        Appearance.applyDockPolicy()
                        SettingsWindowController.shared.show()  // leaving the Dock deactivates the app
                    }
            }
            SettingsCard("Appearance", footer: "Applies to Pocket Owl's popover and this window, not to the whole Mac.") {
                HStack(spacing: 12) {
                    ForEach(AppTheme.allCases, id: \.self) { option in
                        ThemeTile(theme: option, selected: theme == option) { theme = option }
                    }
                }
                .onChange(of: theme) { _, _ in SettingsWindowController.shared.applyTheme() }
                SettingsDivider()
                SettingsRow("Popover background", symbol: "square.on.square",
                            subtitle: "Solid keeps text readable on any wallpaper.") {
                    Picker("Popover background", selection: $background) {
                        ForEach(PanelBackground.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
            SettingsCard("Menu bar") {
                SettingsToggle("Show memory %", symbol: "memorychip",
                               subtitle: "The percentage next to Pocket Owl's icon. Off keeps only the owl.",
                               isOn: $showMemory)
                    .onChange(of: showMemory) { _, visible in
                        if MemoryFeature.shared.isMenuBarItemVisible != visible {
                            MemoryFeature.shared.setMenuBarItemVisible(visible)
                        }
                    }
            }
            SettingsCard("Permissions") {
                SettingsRow("Accessibility", symbol: "hand.raised",
                            subtitle: "Windows and Clipboard need it: to move windows and to paste from your history.") {
                    HStack(spacing: 8) {
                        Label(axTrusted ? "Granted" : "Not granted",
                              systemImage: axTrusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(axTrusted ? .green : .orange)
                        if !axTrusted {
                            Button("Open Settings") { Permissions.openAccessibilitySettings() }
                        }
                    }
                }
            }
        }
        .onReceive(tick) { _ in
            axTrusted = Permissions.accessibilityTrusted
            showMemory = MemoryFeature.shared.isMenuBarItemVisible
            if LaunchAtLogin.isEnabled != launchAtLogin, launchError == nil { launchAtLogin = LaunchAtLogin.isEnabled }
        }
    }

    private func setLaunchAtLogin(_ wanted: Bool) {
        guard wanted != LaunchAtLogin.isEnabled else { return }
        do {
            try LaunchAtLogin.setEnabled(wanted)
            launchError = LaunchAtLogin.status == .requiresApproval
                ? "Approve Pocket Owl in System Settings > General > Login Items." : nil
        } catch {
            log.error("launch at login change failed: \(String(describing: error), privacy: .private)")
            launchError = "Could not change the login item."
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }
}

/// A miniature window in the theme's colors; System is split diagonally.
private struct ThemeTile: View {
    let theme: AppTheme
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                preview
                    .frame(height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.15),
                                      lineWidth: selected ? 2 : 1))
                Text(theme.title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.accentColor : .primary)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.10) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(theme.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var preview: some View {
        switch theme {
        case .light: window(dark: false)
        case .dark: window(dark: true)
        case .system:
            window(dark: false)
                .overlay(window(dark: true).mask(Diagonal()))
        }
    }

    private func window(dark: Bool) -> some View {
        let bg = dark ? Color(white: 0.16) : Color(white: 0.97)
        let bar = dark ? Color(white: 0.24) : Color(white: 0.88)
        let line = dark ? Color(white: 0.38) : Color(white: 0.72)
        return ZStack(alignment: .topLeading) {
            bg
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 5, height: 5) }
                }
                .padding(5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(bar)
                HStack(alignment: .top, spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(bar).frame(width: 22, height: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach([0.9, 0.7, 0.8], id: \.self) { w in
                            GeometryReader { g in Capsule().fill(line).frame(width: g.size.width * w, height: 3) }
                                .frame(height: 3)
                        }
                    }
                }
                .padding(6)
            }
        }
    }
}

/// The lower-right half of a rectangle.
private struct Diagonal: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}
