// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Classifies copied text. Pure.
public enum KindDetector {
    static let linkSchemes: Set<String> = ["http", "https", "mailto"]

    /// `.link` for a single http/https/mailto URL token, `.color` for a CSS-style color, else `.text`.
    public static func kind(forText text: String) -> ClipKind {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isLink(t) { return .link }
        if ColorParser.parse(t) != nil { return .color }
        return .text
    }

    public static func isLink(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(where: { $0.isWhitespace }),
              let url = URL(string: t), let scheme = url.scheme?.lowercased(), linkSchemes.contains(scheme)
        else { return false }
        if scheme == "mailto" { return t.count > "mailto:".count && t.contains("@") }
        return !(url.host ?? "").isEmpty
    }

    /// Web URL for "Open in Browser": only http and https, never other schemes.
    public static func browserURL(for entry: ClipEntry) -> URL? {
        guard entry.kind == .link, let t = entry.text?.trimmingCharacters(in: .whitespacesAndNewlines),
              isLink(t), let url = URL(string: t), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { return nil }
        return url
    }
}

/// Parses `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `rgb()/rgba()` and `hsl()/hsla()`. Pure.
public enum ColorParser {
    public struct RGBA: Equatable, Sendable {
        public var red, green, blue, alpha: Double
    }

    public static func parse(_ raw: String) -> RGBA? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard s.count <= 64 else { return nil }
        if s.hasPrefix("#") { return hex(String(s.dropFirst())) }
        for (prefix, isHSL) in [("rgba(", false), ("rgb(", false), ("hsla(", true), ("hsl(", true)] {
            guard s.hasPrefix(prefix), s.hasSuffix(")") else { continue }
            let body = s.dropFirst(prefix.count).dropLast()
            let parts = body.split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" }).map(String.init)
            guard parts.count == 3 || parts.count == 4 else { return nil }
            return isHSL ? hsl(parts) : rgb(parts)
        }
        return nil
    }

    private static func hex(_ h: String) -> RGBA? {
        guard [3, 6, 8].contains(h.count), h.allSatisfy(\.isHexDigit) else { return nil }
        let digits = h.count == 3 ? h.map { "\($0)\($0)" }.joined() : h
        guard let value = UInt64(digits, radix: 16) else { return nil }
        let hasAlpha = digits.count == 8
        let v = hasAlpha ? value : (value << 8) | 0xFF
        func byte(_ shift: UInt64) -> Double { Double((v >> shift) & 0xFF) / 255 }
        return RGBA(red: byte(24), green: byte(16), blue: byte(8), alpha: byte(0))
    }

    /// "50%" -> 0.5 of `scale`; "128" -> 128.
    private static func number(_ s: String, percentOf scale: Double) -> Double? {
        if s.hasSuffix("%") {
            guard let d = Double(s.dropLast()), d.isFinite else { return nil }
            return d / 100 * scale
        }
        guard let d = Double(s), d.isFinite else { return nil }
        return d
    }

    private static func alpha(_ parts: [String]) -> Double? {
        guard parts.count == 4 else { return 1 }
        guard let a = number(parts[3], percentOf: 1), (0...1).contains(a) else { return nil }
        return a
    }

    private static func rgb(_ parts: [String]) -> RGBA? {
        let c = parts.prefix(3).compactMap { number($0, percentOf: 255) }
        guard c.count == 3, c.allSatisfy({ (0...255).contains($0) }), let a = alpha(parts) else { return nil }
        return RGBA(red: c[0] / 255, green: c[1] / 255, blue: c[2] / 255, alpha: a)
    }

    private static func hsl(_ parts: [String]) -> RGBA? {
        let hueText = parts[0].hasSuffix("deg") ? String(parts[0].dropLast(3)) : parts[0]
        guard let h = Double(hueText), h.isFinite,
              parts[1].hasSuffix("%"), parts[2].hasSuffix("%"),
              let s = number(parts[1], percentOf: 1), let l = number(parts[2], percentOf: 1),
              (0...1).contains(s), (0...1).contains(l), let a = alpha(parts) else { return nil }
        let hue = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        func channel(_ t0: Double) -> Double {
            var t = t0
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1 / 6 { return p + (q - p) * 6 * t }
            if t < 1 / 2 { return q }
            if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
            return p
        }
        return RGBA(red: channel(hue + 1 / 3), green: channel(hue), blue: channel(hue - 1 / 3), alpha: a)
    }
}
