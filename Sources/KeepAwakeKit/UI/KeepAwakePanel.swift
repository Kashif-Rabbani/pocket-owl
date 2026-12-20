// SPDX-License-Identifier: GPL-3.0-or-later
// Keep Awake card for the Nook popover. Original layout written for Nook after
// screenshots 01 (idle) and 04 (active).
import NookCore
import SwiftUI

struct KeepAwakePanel: View {
    @ObservedObject var awake: KeepAwakeManager
    @ObservedObject var prefs: KeepAwakeSettings
    @State private var optionsExpanded = false
    @State private var automationExpanded = false

    private let chipColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("KEEP AWAKE")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 2)
            VStack(alignment: .leading, spacing: 10) {
                headerRow
                chips
                hint
                options
                Divider()
                lidRow
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08)))
        }
    }

    // MARK: - Header: status or extend buttons, master toggle

    private var headerRow: some View {
        HStack(spacing: 6) {
            if awake.isActive, awake.endDate != nil {
                Spacer(minLength: 0)
                ForEach([15, 30, 60], id: \.self) { minutes in
                    Button("+" + KeepAwakeSession.chipTitle(minutes: minutes)) {
                        awake.extend(minutes: minutes)
                    }
                    .buttonStyle(KeepAwakeChipStyle(isSelected: false))
                    .fixedSize()
                }
            } else {
                Text(statusText)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
            }
            Toggle("Keep Awake", isOn: activeBinding)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }

    private var statusText: String {
        guard awake.isActive else { return "The Mac follows its normal energy rules" }
        if awake.sessionTrigger == .automation || awake.waitingForPower {
            return Self.automationStatus(awake.activeAutomationConditions, waitingForPower: awake.waitingForPower)
        }
        return "Active until you turn it off"
    }

    static func automationStatus(_ conditions: Set<KeepAwakeAutomationCondition>, waitingForPower: Bool) -> String {
        if waitingForPower { return "Waiting for power to return…" }
        if conditions == [.externalDisplay] { return "Active while an external display is connected" }
        if conditions == [.power] { return "Active while connected to power" }
        if conditions == [.runningApps] { return "Active while a selected app is running" }
        return "Active because an automatic condition is met"
    }

    private var activeBinding: Binding<Bool> {
        Binding(
            get: { awake.isActive },
            set: { on in
                if on {
                    awake.startLastPick()
                } else if awake.isActive {
                    awake.toggle()
                }
            }
        )
    }

    // MARK: - Chips

    private var selectedChip: KeepAwakeSession.Chip? {
        KeepAwakeSession.selectedChip(isActive: awake.isActive, automatic: awake.sessionTrigger == .automation,
                                      minutes: awake.sessionMinutes, hasEnd: awake.endDate != nil)
    }

    private var chips: some View {
        LazyVGrid(columns: chipColumns, spacing: 6) {
            ForEach(KeepAwakeKeys.durations, id: \.self) { minutes in
                durationChip(minutes)
            }
            KeepAwakeEndTimePicker(
                prefs: prefs,
                activeEnd: selectedChip == .until ? awake.endDate : nil,
                onStop: { awake.toggle() },
                onStart: { awake.activate(until: $0) })
        }
    }

    private func durationChip(_ minutes: Int) -> some View {
        let chip = KeepAwakeSession.Chip.minutes(minutes)
        let selected = selectedChip == chip
        return Button {
            switch KeepAwakeSession.action(tapped: chip, selected: selectedChip) {
            case .stop: awake.toggle()
            case .start: awake.activate(minutes: minutes)
            }
        } label: {
            if selected, let end = awake.endDate {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(KeepAwakeSession.countdownText(remaining: end.timeIntervalSince(context.date)))
                        .monospacedDigit()
                }
            } else {
                Text(KeepAwakeSession.chipTitle(minutes: minutes))
            }
        }
        .buttonStyle(KeepAwakeChipStyle(isSelected: selected))
        .accessibilityLabel(minutes > 0 ? "Keep awake for \(KeepAwakeSession.chipTitle(minutes: minutes))" : "Keep awake indefinitely")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var hint: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            if let percent = awake.batteryProtectionPercent() {
                Label("Battery at \(percent)%. Plug in or lower the battery cutoff to start",
                      systemImage: "battery.25percent")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
            } else {
                Text("Click a chip to start. Click it again to stop")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Options

    private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            disclosureButton(title: "Options", expanded: $optionsExpanded)
            if optionsExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    KeepAwakeIconPicker(prefs: prefs)
                    optionToggle(icon: "display", title: "Allow the display to sleep",
                                 isOn: prefs.binding(KeepAwakeKeys.allowDisplaySleep))
                    optionToggle(icon: "play.circle", title: "Keep Awake when Nook opens",
                                 isOn: prefs.binding(KeepAwakeKeys.startOnLaunch))
                    automationRow
                    optionToggle(icon: "cursorarrow.motionlines", title: "Move pointer slightly",
                                 isOn: prefs.binding(KeepAwakeKeys.jiggle))
                    if prefs[KeepAwakeKeys.jiggle] {
                        jiggleDetails
                    }
                }
                .padding(.leading, 12)
            }
        }
    }

    private func disclosureButton(title: String, expanded: Binding<Bool>) -> some View {
        Button {
            expanded.wrappedValue.toggle()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 12)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var automationRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                automationExpanded.toggle()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    Text("Automation")
                        .font(.system(size: 11.5, weight: .medium))
                    Spacer(minLength: 6)
                    Text(KeepAwakeAutomationView.summary(prefs))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                    Image(systemName: automationExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if automationExpanded {
                KeepAwakeAutomationView(awake: awake, prefs: prefs)
                    .padding(.leading, 23)
            }
        }
    }

    private var jiggleDetails: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Interval")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Interval", selection: prefs.binding(KeepAwakeKeys.jiggleInterval)) {
                    ForEach(KeepAwakeKeys.jiggleIntervals, id: \.self) { Text("\($0) min").tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .fixedSize()
            }
            if !Permissions.accessibilityTrusted {
                HStack {
                    Text("Needs Accessibility permission")
                        .font(.system(size: 10))
                        .foregroundStyle(.red)
                    Spacer()
                    Button("Grant…") {
                        Permissions.requestAccessibility()
                        Permissions.openAccessibilitySettings()
                    }
                    .controlSize(.small)
                }
            }
        }
        .padding(.leading, 23)
    }

    private func optionToggle(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
            Spacer(minLength: 8)
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
    }

    // MARK: - Lid closed

    private var lidRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Keep going with the lid closed")
                    .font(.system(size: 12.5))
                Text(Self.lidCaption(inProgress: awake.clamshellSetupInProgress, failed: awake.clamshellSetupFailed,
                                     active: awake.clamshellActive, preferred: awake.clamshellPreferred,
                                     passwordless: awake.passwordlessClamshell))
                    .font(.system(size: 10))
                    .foregroundStyle(awake.clamshellSetupFailed ? Color.red : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("Keep going with the lid closed", isOn: $awake.clamshellPreferred)
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(awake.clamshellSetupInProgress)
        }
    }

    static func lidCaption(inProgress: Bool, failed: Bool, active: Bool, preferred: Bool, passwordless: Bool) -> String {
        if inProgress { return "Configuring…" }
        if failed { return "Couldn't turn on closed-lid mode. Try again." }
        if active { return "Sleep fully disabled. Mind the power" }
        if preferred { return "Applied whenever Keep Awake is active" }
        return passwordless ? "Ready. Toggles without a password" : "Will ask for the administrator password once"
    }
}

/// Rounded chip: blue fill when selected, subtle fill otherwise.
struct KeepAwakeChipStyle: ButtonStyle {
    var isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 24)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08))
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

extension KeepAwakeSettings {
    func binding<Value>(_ key: SettingKey<Value>) -> Binding<Value> {
        Binding(get: { self[key] }, set: { self[key] = $0 })
    }
}
