// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// A typed defaults key. `decode` sanitizes the untrusted stored value; nil means "use default".
public struct SettingKey<Value>: @unchecked Sendable {
    public let name: String
    public let defaultValue: Value
    let decode: (Any) -> Value?
    let encode: (Value) -> Any?

    public init(_ name: String, default defaultValue: Value,
                decode: @escaping (Any) -> Value?,
                encode: @escaping (Value) -> Any?) {
        self.name = name
        self.defaultValue = defaultValue
        self.decode = decode
        self.encode = encode
    }
}

extension SettingKey where Value == Bool {
    public static func bool(_ name: String, default value: Bool) -> Self {
        Self(name, default: value, decode: { ($0 as? NSNumber)?.boolValue }, encode: { $0 })
    }
}

extension SettingKey where Value == Int {
    /// Stored values outside `range` are clamped into it.
    public static func int(_ name: String, default value: Int, range: ClosedRange<Int>) -> Self {
        Self(name, default: value,
             decode: { raw in
                 guard let number = raw as? NSNumber else { return nil }
                 let d = number.doubleValue
                 guard d.isFinite else { return nil }
                 if d <= Double(range.lowerBound) { return range.lowerBound }
                 if d >= Double(range.upperBound) { return range.upperBound }
                 return Int(d)
             },
             encode: { min(max($0, range.lowerBound), range.upperBound) })
    }
}

extension SettingKey where Value == Double {
    /// Non-finite values fall back to the default; others are clamped into `range`.
    public static func double(_ name: String, default value: Double, range: ClosedRange<Double>) -> Self {
        Self(name, default: value,
             decode: { raw in
                 guard let d = (raw as? NSNumber)?.doubleValue, d.isFinite else { return nil }
                 return min(max(d, range.lowerBound), range.upperBound)
             },
             encode: { min(max($0, range.lowerBound), range.upperBound) })
    }
}

extension SettingKey where Value == String {
    /// Strings longer than `maxLength` fall back to the default.
    public static func string(_ name: String, default value: String, maxLength: Int = 4096) -> Self {
        Self(name, default: value,
             decode: { raw in (raw as? String).flatMap { $0.count <= maxLength ? $0 : nil } },
             encode: { $0 })
    }
}

extension SettingKey where Value == [String] {
    /// Non-string elements are dropped; at most `maxCount` elements are kept.
    public static func strings(_ name: String, default value: [String], maxCount: Int = 1000) -> Self {
        Self(name, default: value,
             decode: { raw in (raw as? [Any]).map { Array($0.compactMap { $0 as? String }.prefix(maxCount)) } },
             encode: { $0 })
    }
}

extension SettingKey where Value: RawRepresentable, Value.RawValue == String {
    /// Unknown raw values fall back to the default.
    public static func enumeration(_ name: String, default value: Value) -> Self {
        Self(name, default: value, decode: { ($0 as? String).flatMap(Value.init(rawValue:)) }, encode: { $0.rawValue })
    }
}

extension SettingKey where Value == Shortcut? {
    /// `{keyCode, modifierFlags}` dict. A stored empty value means "no shortcut".
    public static func shortcut(_ name: String, default value: Shortcut?) -> Self {
        Self(name, default: value,
             decode: { raw in
                 if let dict = raw as? [String: Any] {
                     return dict.isEmpty ? .some(nil) : Shortcut(dictionary: dict).map { .some($0) }
                 }
                 return nil
             },
             encode: { $0?.dictionary ?? [String: Any]() })
    }
}

/// Typed access to an injectable `UserDefaults`. Tests pass a suite.
public final class Settings: @unchecked Sendable {
    public static let shared = Settings()

    public let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public subscript<Value>(key: SettingKey<Value>) -> Value {
        get {
            guard let raw = defaults.object(forKey: key.name) else { return key.defaultValue }
            return key.decode(raw) ?? key.defaultValue
        }
        set {
            if let encoded = key.encode(newValue) {
                defaults.set(encoded, forKey: key.name)
            } else {
                defaults.removeObject(forKey: key.name)
            }
        }
    }

    public func reset<Value>(_ key: SettingKey<Value>) {
        defaults.removeObject(forKey: key.name)
    }
}
