// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import NookCore
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
    @State private var launchAtLogin = LaunchAtLogin.isEnabled
    @State private var launchError: String?
    @State private var axTrusted = Permissions.accessibilityTrusted
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let log = Log.make("settings")

    var body: some View {
        Form {
            Section {
                Toggle("Launch Nook at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, wanted in setLaunchAtLogin(wanted) }
                if let launchError {
                    Text(launchError).font(.caption).foregroundStyle(.red)
                }
            }
            Section("Accessibility") {
                HStack {
                    Label(axTrusted ? "Granted" : "Not granted",
                          systemImage: axTrusted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(axTrusted ? .green : .orange)
                    Spacer()
                    Button("Open Accessibility Settings…") { Permissions.openAccessibilitySettings() }
                }
                Text("Needed for window management and pasting from clipboard history.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("About") {
                LabeledContent("Version", value: Self.version)
                ScrollView {
                    Text(Self.licenses)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 160)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(tick) { _ in
            axTrusted = Permissions.accessibilityTrusted
            if LaunchAtLogin.isEnabled != launchAtLogin, launchError == nil { launchAtLogin = LaunchAtLogin.isEnabled }
        }
    }

    private func setLaunchAtLogin(_ wanted: Bool) {
        guard wanted != LaunchAtLogin.isEnabled else { return }
        do {
            try LaunchAtLogin.setEnabled(wanted)
            launchError = LaunchAtLogin.status == .requiresApproval
                ? "Approve Nook in System Settings > General > Login Items." : nil
        } catch {
            log.error("launch at login change failed: \(String(describing: error), privacy: .private)")
            launchError = "Could not change the login item."
            launchAtLogin = LaunchAtLogin.isEnabled
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info?["CFBundleVersion"] as? String
        return build.map { "\(short) (\($0))" } ?? short
    }

    /// Full NOTICE when shipped as a data asset named "NOTICE"; otherwise this summary.
    static var licenses: String {
        if let data = NSDataAsset(name: "NOTICE")?.data, let text = String(data: data, encoding: .utf8) {
            return text
        }
        return """
        Nook is licensed under the GNU General Public License, version 3 or later.

        Includes code ported from or derived from:
        • Rectangle: MIT License, Copyright (c) 2019-2026 Ryan Hanson; based on Spectacle, Copyright (c) 2017 Eric Czarny.
        • Stats: MIT License, Copyright (c) 2019 Serhiy Mytrovtsiy.
        • A GPL-3.0-or-later utilities project (Keep Awake, disk card, clipboard behavior).

        Full notices and license texts: NOTICE and LICENSE in the source repository.
        """
    }
}
