// SPDX-License-Identifier: GPL-3.0-or-later
// Pure session rules for the Keep Awake panel: end dates, extending, the countdown
// text on the active chip, and what a chip click does.
import Foundation

struct KeepAwakeSession: Equatable {
    /// nil = indefinite.
    var end: Date?
    /// The preset chip the session started from; nil for "Until…" or automation.
    var minutes: Int?

    /// `minutes <= 0` is indefinite.
    static func starting(minutes: Int, now: Date) -> KeepAwakeSession {
        KeepAwakeSession(end: minutes > 0 ? now.addingTimeInterval(TimeInterval(minutes) * 60) : nil,
                         minutes: minutes)
    }

    /// Adds time from the later of the current end and now. Indefinite sessions
    /// have nothing to extend and stay as they are.
    func extended(minutes: Int, now: Date) -> KeepAwakeSession {
        guard let end, minutes > 0 else { return self }
        return KeepAwakeSession(end: Self.extendedEnd(current: end, minutes: minutes, now: now), minutes: self.minutes)
    }

    static func extendedEnd(current: Date, minutes: Int, now: Date) -> Date {
        max(current, now).addingTimeInterval(TimeInterval(minutes) * 60)
    }

    /// "1:59:53" or "58:12"; nil for an indefinite session.
    func countdownText(now: Date) -> String? {
        end.map { Self.countdownText(remaining: $0.timeIntervalSince(now)) }
    }

    static func countdownText(remaining: TimeInterval) -> String {
        let total = remaining.isFinite ? max(0, Int(remaining.rounded(.up))) : 0
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%d:%02d", minutes, seconds)
    }

    // MARK: - Chips

    enum Chip: Hashable {
        case minutes(Int)
        case until
    }

    enum ChipAction: Equatable {
        case start(Chip)
        case stop
    }

    /// The chip shown as selected. Automatic sessions highlight none.
    static func selectedChip(isActive: Bool, automatic: Bool, minutes: Int?, hasEnd: Bool) -> Chip? {
        guard isActive, !automatic else { return nil }
        if let minutes { return .minutes(minutes) }
        return hasEnd ? .until : nil
    }

    /// Click a chip to start (or switch to) it; click the selected chip again to stop.
    static func action(tapped: Chip, selected: Chip?) -> ChipAction {
        tapped == selected ? .stop : .start(tapped)
    }

    static func chipTitle(minutes: Int) -> String {
        switch minutes {
        case ..<1: "∞"
        case ..<60: "\(minutes)m"
        default: minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
        }
    }
}
