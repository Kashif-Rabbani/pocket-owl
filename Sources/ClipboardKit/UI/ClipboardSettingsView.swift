// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import NookCore
import SwiftUI
import UniformTypeIdentifiers

/// Clipboard tab of the settings window.
struct ClipboardSettingsView: View {
    let settings: ClipboardSettings
    let store: ClipboardStore?
    let startError: String?

    @State private var maxItems = 500
    @State private var retentionDays = 30
    @State private var sequenceTimeout = 60
    @State private var updateHistory = true
    @State private var disabledApps: [String] = []

    static let maxItemChoices = [100, 250, 500, 1000, 2500, 5000]
    static let retentionChoices: [(days: Int, title: String)] = [(1, "1 Day"), (7, "7 Days"), (30, "30 Days"),
                                                                (90, "90 Days"), (365, "1 Year")]
    static let timeoutChoices: [(seconds: Int, title: String)] = [(15, "15 Seconds"), (30, "30 Seconds"), (60, "1 Minute"),
                                                                 (120, "2 Minutes"), (300, "5 Minutes"), (600, "10 Minutes")]

    var body: some View {
        Form {
            if let startError {
                Section {
                    Label(startError, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
            }
            Section {
                HStack { // not LabeledContent: it stacks AppKit recorders under the label
                    Text("Open history")
                    Spacer()
                    ShortcutField(settings: settings.settings, key: ClipboardSettings.hotkeyKey)
                        .frame(width: 140, height: 22)
                }
                Toggle("Move used items to the top", isOn: $updateHistory)
                    .onChange(of: updateHistory) { _, v in settings.updateHistoryAfterAction = v }
                Picker("Keep history for", selection: $retentionDays) {
                    ForEach(Self.withCurrent(retentionDays, Self.retentionChoices.map { ($0.days, $0.title) }, unit: "Days"),
                            id: \.0) { Text($0.1).tag($0.0) }
                }
                .onChange(of: retentionDays) { _, v in settings.retentionDays = v; store?.trim() }
                Picker("Maximum entries", selection: $maxItems) {
                    ForEach(Self.withCurrent(maxItems, Self.maxItemChoices.map { ($0, "\($0)") }, unit: ""), id: \.0) {
                        Text($0.1).tag($0.0)
                    }
                }
                .onChange(of: maxItems) { _, v in settings.maxItems = v; store?.trim() }
            } header: {
                Text("Clipboard History")
            } footer: {
                Text("Copied or pasted items move to the top of the history.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                HStack { // not LabeledContent: it stacks AppKit recorders under the label
                    Text("Shortcut")
                    Spacer()
                    ShortcutField(settings: settings.settings, key: ClipboardSettings.sequenceHotkeyKey)
                        .frame(width: 140, height: 22)
                }
                Picker("Sequence timeout", selection: $sequenceTimeout) {
                    ForEach(Self.withCurrent(sequenceTimeout, Self.timeoutChoices.map { ($0.seconds, $0.title) }, unit: "Seconds"),
                            id: \.0) { Text($0.1).tag($0.0) }
                }
                .onChange(of: sequenceTimeout) { _, v in settings.sequenceTimeout = TimeInterval(v) }
            } header: {
                Text("Paste Sequentially")
            } footer: {
                Text("Each press pastes the next older entry.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                ForEach(disabledApps, id: \.self) { bundleID in
                    HStack {
                        if let icon = AppIcons.icon(bundleID: bundleID) {
                            Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                        }
                        Text(AppIcons.name(bundleID: bundleID))
                        Spacer()
                        Button {
                            disabledApps.removeAll { $0 == bundleID }
                            settings.disabledApps = disabledApps
                        } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain)
                            .help("Remove")
                    }
                }
                Button("Add App…", action: addApp)
            } header: {
                Text("Disabled Applications")
            } footer: {
                Text("Nothing copied in these apps is recorded.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button("Clear History…", role: .destructive) {
                    guard let store else { return }
                    if Confirm.destructive(title: "Clear clipboard history?",
                                           detail: "Every entry, pinned ones included, is deleted. This cannot be undone.",
                                           button: "Clear History") {
                        if !store.deleteAll(keepPinned: false) {
                            let alert = NSAlert()
                            alert.messageText = "History cleared, but the encryption key was not replaced"
                            alert.informativeText = "Old backups of the history may still open with the current key. Try Clear History again."
                            alert.runModal()
                        }
                    }
                }
                .disabled(store == nil)
            } footer: {
                Text("History stays on this Mac, encrypted with a key kept in your login Keychain. It is never synced.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .pickerStyle(.menu)
        .onAppear(perform: load)
    }

    private func load() {
        maxItems = settings.maxItems
        retentionDays = settings.retentionDays
        sequenceTimeout = Int(settings.sequenceTimeout)
        updateHistory = settings.updateHistoryAfterAction
        disabledApps = settings.disabledApps
    }

    /// Keeps a sanitized stored value that is not one of the presets selectable.
    static func withCurrent(_ current: Int, _ choices: [(Int, String)], unit: String) -> [(Int, String)] {
        guard !choices.contains(where: { $0.0 == current }) else { return choices }
        return (choices + [(current, unit.isEmpty ? "\(current)" : "\(current) \(unit)")]).sorted { $0.0 < $1.0 }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Disable"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier, !disabledApps.contains(id) else { continue }
            disabledApps.append(id)
        }
        settings.disabledApps = disabledApps
    }
}

/// Shortcut recorder bound to a defaults key; `HotKeyCenter.bind` picks up the change.
struct ShortcutField: NSViewRepresentable {
    let settings: NookCore.Settings
    let key: SettingKey<Shortcut?>

    func makeNSView(context: Context) -> ShortcutRecorderView {
        let view = ShortcutRecorderView(frame: NSRect(x: 0, y: 0, width: 140, height: 22))
        view.shortcut = settings[key]
        let settings = settings
        let key = key
        view.onChange = { settings[key] = $0 }
        return view
    }

    /// Fixed size, so a Form row keeps the recorder beside its label instead of wrapping it onto its own line.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ShortcutRecorderView, context: Context) -> CGSize? {
        CGSize(width: 140, height: 22)
    }

    func updateNSView(_ view: ShortcutRecorderView, context: Context) {}
}
