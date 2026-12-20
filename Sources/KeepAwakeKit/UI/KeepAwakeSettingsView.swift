// SPDX-License-Identifier: GPL-3.0-or-later
// Keep Awake tab of the Pocket Owl settings window.
import AppKit
import OwlCore
import SwiftUI

struct KeepAwakeSettingsView: View {
    @ObservedObject var awake: KeepAwakeManager
    @ObservedObject var prefs: KeepAwakeSettings
    @State private var removing = false

    var body: some View {
        Form {
            Section("General") {
                HStack { // not LabeledContent: it stacks AppKit recorders under the label
                    Text("Toggle shortcut")
                    Spacer()
                    ShortcutField(prefs: prefs)
                        .frame(width: 140, height: 22)
                }
                Picker("Default duration", selection: prefs.binding(KeepAwakeKeys.duration)) {
                    ForEach(KeepAwakeKeys.durations, id: \.self) { minutes in
                        Text(minutes == 0 ? "Until turned off" : KeepAwakeSession.chipTitle(minutes: minutes)).tag(minutes)
                    }
                }
                Toggle("Keep Awake when Pocket Owl opens", isOn: prefs.binding(KeepAwakeKeys.startOnLaunch))
                Toggle("Allow the display to sleep", isOn: prefs.binding(KeepAwakeKeys.allowDisplaySleep))
                Toggle("Move pointer slightly", isOn: prefs.binding(KeepAwakeKeys.jiggle))
                Picker("Pointer interval", selection: prefs.binding(KeepAwakeKeys.jiggleInterval)) {
                    ForEach(KeepAwakeKeys.jiggleIntervals, id: \.self) { Text("\($0) min").tag($0) }
                }
                .disabled(!prefs[KeepAwakeKeys.jiggle])
            }
            Section {
                Picker("Stop when battery is at", selection: prefs.binding(KeepAwakeKeys.batteryCutoff)) {
                    ForEach(KeepAwakeKeys.batteryCutoffs, id: \.self) { percent in
                        Text(percent == 0 ? "Never" : "\(percent)%").tag(percent)
                    }
                }
            } header: {
                Text("Battery protection")
            } footer: {
                Text("Keeps a forgotten session from draining the battery.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Keep going with the lid closed", isOn: $awake.clamshellPreferred)
                    .disabled(awake.clamshellSetupInProgress)
                LabeledContent {
                    Button("Remove rule…") {
                        removing = true
                        awake.removeClamshellRule { _ in
                            removing = false
                            awake.refreshPasswordlessStatus()
                        }
                    }
                    .disabled(removing || !(awake.passwordlessClamshell || awake.clamshellRuleFilePresent))
                } label: {
                    Text(awake.passwordlessClamshell ? "Rule installed" : "Rule not installed")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Closed lid")
            } footer: {
                Text("Fully disables sleep while Keep Awake is active, and is reverted when the session ends or Pocket Owl quits. The first use asks for the administrator password once to install a rule at \(ClamshellRule.rulePath) that allows only “pmset disablesleep 1” and “pmset disablesleep 0” for your user. Prefer using it plugged in.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .pickerStyle(.menu)
        .onAppear { awake.refreshPasswordlessStatus() }
    }
}

/// OwlCore's recorder bound to the Keep Awake hotkey key.
private struct ShortcutField: NSViewRepresentable {
    let prefs: KeepAwakeSettings

    func makeNSView(context: Context) -> ShortcutRecorderView {
        let view = ShortcutRecorderView(frame: .zero)
        view.shortcut = prefs[KeepAwakeKeys.hotkey]
        view.validator = { $0.isValidGlobalShortcut }
        view.onChange = { prefs[KeepAwakeKeys.hotkey] = $0 }
        return view
    }

    /// Fixed size, so a Form row keeps the recorder beside its label instead of wrapping it onto its own line.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ShortcutRecorderView, context: Context) -> CGSize? {
        CGSize(width: 140, height: 22)
    }

    func updateNSView(_ view: ShortcutRecorderView, context: Context) {
        if !view.isRecording { view.shortcut = prefs[KeepAwakeKeys.hotkey] }
    }
}
