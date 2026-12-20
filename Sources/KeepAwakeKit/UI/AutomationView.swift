// SPDX-License-Identifier: GPL-3.0-or-later
// Automation options: start when an external display, power or a selected app is
// present (any/all), power-disconnect grace, pause while locked, battery cutoff.
import AppKit
import NookCore
import SwiftUI
import UniformTypeIdentifiers

struct KeepAwakeAutomationView: View {
    @ObservedObject var awake: KeepAwakeManager
    @ObservedObject var prefs: KeepAwakeSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                conditionTile("External display", icon: "display", key: KeepAwakeKeys.externalDisplay)
                conditionTile("Power", icon: "powerplug.fill", key: KeepAwakeKeys.power)
                conditionTile("Apps", icon: "app.fill", key: KeepAwakeKeys.runningApps)
            }
            // One condition cannot be combined with anything.
            if selectedCount > 1 {
                Picker("Match", selection: binding(KeepAwakeKeys.requireAll)) {
                    Text("Any").tag(false)
                    Text("All").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
            }
            if prefs[KeepAwakeKeys.power] {
                row("Delay after unplugging") {
                    Picker("Delay after unplugging", selection: binding(KeepAwakeKeys.powerGrace)) {
                        ForEach(KeepAwakeKeys.powerGraceSeconds, id: \.self) { Text("\($0) s").tag($0) }
                    }
                }
            }
            if prefs[KeepAwakeKeys.runningApps] {
                appList
            }
            HStack(spacing: 7) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 14)
                Text("Pause while the Mac is locked")
                    .font(.system(size: 11))
                Spacer()
                Toggle("Pause while the Mac is locked", isOn: binding(KeepAwakeKeys.pauseWhenLocked))
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
            }
            row("Stop when battery is at") {
                Picker("Stop when battery is at", selection: binding(KeepAwakeKeys.batteryCutoff)) {
                    ForEach(KeepAwakeKeys.batteryCutoffs, id: \.self) { percent in
                        Text(percent == 0 ? "Never" : "\(percent)%").tag(percent)
                    }
                }
            }
        }
    }

    /// "Off" or the enabled conditions, for the collapsed Automation row.
    static func summary(_ prefs: KeepAwakeSettings) -> String {
        var parts: [String] = []
        if prefs[KeepAwakeKeys.externalDisplay] { parts.append("Display") }
        if prefs[KeepAwakeKeys.power] { parts.append("Power") }
        if prefs[KeepAwakeKeys.runningApps] { parts.append("Apps") }
        guard !parts.isEmpty else { return "Off" }
        return parts.joined(separator: prefs[KeepAwakeKeys.requireAll] ? " + " : ", ")
    }

    private var selectedCount: Int {
        [KeepAwakeKeys.externalDisplay, KeepAwakeKeys.power, KeepAwakeKeys.runningApps].filter { prefs[$0] }.count
    }

    /// Writes, then lets the manager resume evaluation after a manual stop.
    private func binding<Value>(_ key: SettingKey<Value>) -> Binding<Value> {
        Binding(get: { prefs[key] }, set: { prefs[key] = $0; awake.automationPreferencesDidChange() })
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11))
            Spacer()
            content()
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
        }
    }

    private func conditionTile(_ title: String, icon: String, key: SettingKey<Bool>) -> some View {
        let selected = prefs[key]
        return Button {
            prefs[key] = !selected
            awake.automationPreferencesDidChange()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(selected ? Color.accentColor.opacity(0.4) : Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var appList: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(prefs[KeepAwakeKeys.runningAppBundleIDs], id: \.self) { bundleID in
                HStack(spacing: 6) {
                    Text(Self.appName(bundleID))
                        .font(.system(size: 11))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        prefs[KeepAwakeKeys.runningAppBundleIDs].removeAll { $0 == bundleID }
                        awake.automationPreferencesDidChange()
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(Self.appName(bundleID))")
                }
            }
            Button("Add an app…", action: addApp)
                .controlSize(.small)
            Text("Starts while any of these apps is open, even in the background.")
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
        }
    }

    private static func appName(_ bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path)
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        prefs[KeepAwakeKeys.runningAppBundleIDs] = prefs[KeepAwakeKeys.runningAppBundleIDs] + ids
        awake.automationPreferencesDidChange()
    }
}
