// SPDX-License-Identifier: GPL-3.0-or-later
// The "Until…" chip: pick an end time, start from the popover. While its session
// runs the chip shows the end time, and a click stops it like any chip.
import SwiftUI

struct KeepAwakeEndTimePicker: View {
    @ObservedObject var prefs: KeepAwakeSettings
    /// The end of a running "until" session, shown on the highlighted chip.
    var activeEnd: Date?
    var onStop: () -> Void
    var onStart: (Date) -> Void

    @State private var isPresented = false
    @State private var draft = Date()

    var body: some View {
        Button {
            if activeEnd != nil {
                onStop()
            } else {
                let saved = prefs[KeepAwakeKeys.untilTime]
                draft = saved > 0 ? Date(timeIntervalSinceReferenceDate: saved) : Date().addingTimeInterval(3600)
                isPresented.toggle()
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "clock")
                if let activeEnd {
                    Text(activeEnd, style: .time)
                } else {
                    Text("Until…")
                }
            }
        }
        .buttonStyle(KeepAwakeChipStyle(isSelected: activeEnd != nil))
        .accessibilityLabel("Keep awake until a time")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                DatePicker("Until", selection: $draft, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.field)
                HStack {
                    Text(Self.summary(picked: draft, now: Date()))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Start") {
                        isPresented = false
                        onStart(KeepAwakeAutomationSupport.resolvedUntilDate(picked: draft, now: Date()))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(12)
            .frame(width: 220)
        }
    }

    /// "Today · 2h 5m" style hint for the resolved end.
    static func summary(picked: Date, now: Date) -> String {
        let end = KeepAwakeAutomationSupport.resolvedUntilDate(picked: picked, now: now)
        let day = Calendar.current.isDate(end, inSameDayAs: now) ? "Today" : "Tomorrow"
        let left = DateComponentsFormatter()
        left.unitsStyle = .abbreviated
        left.allowedUnits = [.hour, .minute]
        return "\(day) · \(left.string(from: max(60, end.timeIntervalSince(now))) ?? "")"
    }
}
