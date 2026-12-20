// SPDX-License-Identifier: GPL-3.0-or-later
// Keep Awake preferences over OwlCore.Settings. Every stored value is untrusted:
// each key sanitizes on read (enum fallback, allowed-value sets, clamps).
import AppKit
import Combine
import OwlCore

/// owl mark variants first, then SF Symbols. An unknown stored value (e.g. the old "tray") falls back to `.owl`.
enum KeepAwakeActiveIcon: String, CaseIterable, Identifiable {
    case owl, owlOutline, owlWink, owlNight, owlLook, owlEyes
    case coffee, eye, moon, lightbulb

    var id: String { rawValue }

    /// Non-nil for the owl mark variants.
    var glyphStyle: OwlGlyph.Style? {
        switch self {
        case .owl: .solid
        case .owlOutline: .outline
        case .owlWink: .wink
        case .owlNight: .night
        case .owlLook: .look
        case .owlEyes: .eyes
        case .coffee, .eye, .moon, .lightbulb: nil
        }
    }

    /// Non-nil for the SF Symbol icons.
    var symbol: String? {
        switch self {
        case .coffee: "cup.and.saucer.fill"
        case .eye: "eye.fill"
        case .moon: "moon.fill"
        case .lightbulb: "lightbulb.fill"
        default: nil
        }
    }

    var title: String {
        switch self {
        case .owl: "Owl"
        case .owlOutline: "Owl outline"
        case .owlWink: "Owl wink"
        case .owlNight: "Night owl"
        case .owlLook: "Owl looking"
        case .owlEyes: "Owl eyes"
        case .coffee: "Coffee"
        case .eye: "Eye"
        case .moon: "Moon"
        case .lightbulb: "Lightbulb"
        }
    }
}

enum KeepAwakeIconTint: String, CaseIterable, Identifiable {
    case orange, green, blue, purple, pink, none

    var id: String { rawValue }

    /// nil = template (follows the menu bar's own color).
    var color: NSColor? {
        switch self {
        case .orange: .systemOrange
        case .green: .systemGreen
        case .blue: .systemBlue
        case .purple: .systemPurple
        case .pink: .systemPink
        case .none: nil
        }
    }

    var title: String {
        switch self {
        case .orange: "Orange"
        case .green: "Green"
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .none: "No color"
        }
    }
}

/// A manual session saved so a relaunch resumes it. `end` 0 = indefinite.
struct SavedKeepAwakeSession: Equatable {
    var end: Double
    var minutes: Int?
}

enum KeepAwakeKeys {
    /// Chip durations in minutes; 0 = indefinite (∞).
    static let durations = [15, 30, 60, 120, 240, 480, 0]
    static let jiggleIntervals = [1, 2, 5, 10, 15]
    static let batteryCutoffs = [0, 5, 10, 15, 20]
    static let powerGraceSeconds = Array(stride(from: 0, through: 60, by: 5))
    static let maxBundleIDs = 50

    static let duration = SettingKey<Int>.allowed("keepAwake.durationMinutes", default: 60, in: durations)
    static let usesUntil = SettingKey<Bool>.bool("keepAwake.usesUntil", default: false)
    static let untilTime = SettingKey<Double>.double("keepAwake.untilTime", default: 0,
                                                     range: 0...Date.distantFuture.timeIntervalSinceReferenceDate)
    static let savedSession = SettingKey<SavedKeepAwakeSession?>(
        "keepAwake.savedSession", default: nil,
        decode: { raw in
            guard let dict = raw as? [String: Any] else { return nil }
            guard let end = (dict["end"] as? NSNumber)?.doubleValue, end.isFinite,
                  end >= 0, end <= Date.distantFuture.timeIntervalSinceReferenceDate else { return .some(nil) }
            let minutes = (dict["minutes"] as? NSNumber)?.intValue
            return .some(SavedKeepAwakeSession(end: end,
                                               minutes: minutes.flatMap { durations.contains($0) ? $0 : nil }))
        },
        encode: { session in
            guard let session else { return nil }
            var dict: [String: Any] = ["end": session.end]
            if let minutes = session.minutes { dict["minutes"] = minutes }
            return dict
        })

    static let activeIcon = SettingKey<KeepAwakeActiveIcon>.enumeration("keepAwake.activeIcon", default: .owl)
    static let iconTint = SettingKey<KeepAwakeIconTint>.enumeration("keepAwake.iconTint", default: .orange)
    static let allowDisplaySleep = SettingKey<Bool>.bool("keepAwake.allowDisplaySleep", default: false)
    static let startOnLaunch = SettingKey<Bool>.bool("keepAwake.startOnLaunch", default: false)
    static let jiggle = SettingKey<Bool>.bool("keepAwake.jiggle", default: false)
    static let jiggleInterval = SettingKey<Int>.allowed("keepAwake.jiggleIntervalMinutes", default: 5, in: jiggleIntervals)
    static let lidClosed = SettingKey<Bool>.bool("keepAwake.lidClosed", default: false)
    /// Recovery marker: set before lid sleep is disabled, cleared once it is restored.
    static let sleepDisabledMarker = SettingKey<Bool>.bool("keepAwake.sleepDisabledMarker", default: false)

    static let externalDisplay = SettingKey<Bool>.bool("keepAwake.auto.externalDisplay", default: false)
    static let power = SettingKey<Bool>.bool("keepAwake.auto.power", default: false)
    static let runningApps = SettingKey<Bool>.bool("keepAwake.auto.runningApps", default: false)
    static let runningAppBundleIDs = SettingKey<[String]>(
        "keepAwake.auto.bundleIDs", default: [],
        decode: { raw in (raw as? [Any]).map { sanitizedBundleIDs($0.compactMap { $0 as? String }) } },
        encode: { sanitizedBundleIDs($0) })
    static let requireAll = SettingKey<Bool>.bool("keepAwake.auto.requireAll", default: false)
    static let powerGrace = SettingKey<Int>.allowed("keepAwake.auto.powerGraceSeconds", default: 0, in: powerGraceSeconds)
    static let pauseWhenLocked = SettingKey<Bool>.bool("keepAwake.auto.pauseWhenLocked", default: false)
    static let batteryCutoff = SettingKey<Int>.allowed("keepAwake.batteryCutoffPercent", default: 10, in: batteryCutoffs)

    static let hotkey = SettingKey<Shortcut?>.shortcut("keepAwake.hotkey", default: nil)

    /// Reverse-DNS characters only, at most 255 each, no duplicates, at most `maxBundleIDs`.
    static func sanitizedBundleIDs(_ ids: [String]) -> [String] {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-_")
        var seen = Set<String>()
        var result: [String] = []
        for raw in ids {
            let id = raw.trimmingCharacters(in: .whitespaces)
            guard !id.isEmpty, id.count <= 255,
                  id.unicodeScalars.allSatisfy(allowed.contains),
                  seen.insert(id).inserted else { continue }
            result.append(id)
            if result.count == maxBundleIDs { break }
        }
        return result
    }
}

extension SettingKey where Value == Int {
    /// Values not in `allowed` fall back to the default.
    static func allowed(_ name: String, default value: Int, in allowed: [Int]) -> Self {
        Self(name, default: value,
             decode: { raw in
                 guard let number = raw as? NSNumber, number.doubleValue == Double(number.intValue) else { return nil }
                 return allowed.contains(number.intValue) ? number.intValue : nil
             },
             encode: { allowed.contains($0) ? $0 : value })
    }
}

/// Typed, observable access to the Keep Awake keys. Views bind through it; the
/// manager reads it. Changes made anywhere to the defaults republish.
final class KeepAwakeSettings: ObservableObject {
    static let shared = KeepAwakeSettings(store: .shared)

    let store: Settings
    private var observer: NSObjectProtocol?

    init(store: Settings) {
        self.store = store
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: store.defaults, queue: .main
        ) { [weak self] _ in
            // Deferred: a defaults write during a SwiftUI update would otherwise republish mid-update.
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    subscript<Value>(key: SettingKey<Value>) -> Value {
        get { store[key] }
        set { store[key] = newValue }
    }

    func reset<Value>(_ key: SettingKey<Value>) { store.reset(key) }
}
