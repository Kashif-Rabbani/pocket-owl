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
        Form {
            Section {
                Toggle("Launch Pocket Owl at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, wanted in setLaunchAtLogin(wanted) }
            } footer: {
                if let launchError {
                    Text(launchError).font(.caption).foregroundStyle(.red)
                }
            }
            Section {
                Picker("Theme", selection: $theme) {
                    ForEach(AppTheme.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: theme) { _, _ in SettingsWindowController.shared.applyTheme() }
                Picker("Popover background", selection: $background) {
                    ForEach(PanelBackground.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Show Pocket Owl in the Dock", isOn: $showInDock)
                    .onChange(of: showInDock) { _, _ in
                        Appearance.applyDockPolicy()
                        SettingsWindowController.shared.show()  // leaving the Dock deactivates the app
                    }
            } header: {
                Text("Appearance")
            } footer: {
                Text("Theme applies to the popover and this window. Solid keeps text readable on any wallpaper. In the Dock, Pocket Owl also gets an app menu.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Show memory % in the menu bar", isOn: $showMemory)
                    .onChange(of: showMemory) { _, visible in
                        if MemoryFeature.shared.isMenuBarItemVisible != visible {
                            MemoryFeature.shared.setMenuBarItemVisible(visible)
                        }
                    }
            } header: {
                Text("Menu bar")
            } footer: {
                Text("The percentage next to Pocket Owl's icon. Turn off to keep only the Pocket Owl icon.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent {
                    Button("Open Accessibility Settings") { Permissions.openAccessibilitySettings() }
                } label: {
                    Label(axTrusted ? "Granted" : "Not granted",
                          systemImage: axTrusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(axTrusted ? .green : .orange)
                }
            } header: {
                Text("Accessibility")
            } footer: {
                Text("Windows and Clipboard need it: to move windows and to paste from your history.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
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
