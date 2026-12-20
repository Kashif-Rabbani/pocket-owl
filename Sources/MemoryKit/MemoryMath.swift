// SPDX-License-Identifier: GPL-3.0-or-later
// Derived from Stats (MIT, (c) Serhiy Mytrovtsiy): used/app/free formulas and pressure levels.
import Foundation

/// Raw VM page counts as reported by `host_statistics64(HOST_VM_INFO64)`.
public struct VMPages: Sendable, Equatable {
    public var active: UInt64 = 0
    public var inactive: UInt64 = 0
    public var speculative: UInt64 = 0
    public var wired: UInt64 = 0
    public var compressed: UInt64 = 0
    public var purgeable: UInt64 = 0
    public var external: UInt64 = 0

    public init(active: UInt64 = 0, inactive: UInt64 = 0, speculative: UInt64 = 0, wired: UInt64 = 0,
                compressed: UInt64 = 0, purgeable: UInt64 = 0, external: UInt64 = 0) {
        self.active = active
        self.inactive = inactive
        self.speculative = speculative
        self.wired = wired
        self.compressed = compressed
        self.purgeable = purgeable
        self.external = external
    }
}

public enum MemoryPressure: Sendable, Equatable {
    case normal, warning, critical

    /// `kern.memorystatus_vm_pressure_level`: 2 = warning, 4 = critical, anything else normal.
    public init(level: Int) {
        switch level {
        case 2: self = .warning
        case 4: self = .critical
        default: self = .normal
        }
    }

    /// Gauge needle position 0...1: inside this level's third of the dial, refined by `percent`.
    public func needle(percent: Int?) -> Double {
        let base: Double = switch self { case .normal: 0; case .warning: 1.0 / 3; case .critical: 2.0 / 3 }
        let within = percent.map { min(max(Double($0) / 100, 0), 1) } ?? 0.5
        return base + within / 3
    }

    public var label: String {
        switch self {
        case .normal: "Normal"
        case .warning: "Warning"
        case .critical: "Critical"
        }
    }
}

public struct MemoryUsage: Sendable, Equatable {
    public var total: UInt64
    public var used: UInt64
    public var app: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    public var free: UInt64
    public var swapUsed: UInt64
    public var pressure: MemoryPressure
    /// 100 - `kern.memorystatus_level`, when the kernel reports it. Positions the gauge needle.
    public var pressurePercent: Int? = nil

    /// Used fraction of physical memory, 0...1.
    public var fraction: Double { total == 0 ? 0 : min(1, Double(used) / Double(total)) }
    /// Whole percent for the menu-bar label and ring.
    public var percent: Int { Int((fraction * 100).rounded()) }
}

public enum MemoryMath {
    /// Untrusted kernel numbers are clamped so a bad sample never underflows.
    public static func usage(pages p: VMPages, pageSize: UInt64, total: UInt64,
                             swapUsed: UInt64 = 0, pressureLevel: Int = 1, memoryLevel: Int? = nil) -> MemoryUsage {
        let gross = (p.active &+ p.inactive &+ p.speculative &+ p.wired &+ p.compressed) &* pageSize
        let cache = (p.purgeable &+ p.external) &* pageSize
        let used = min(total, gross > cache ? gross - cache : 0)
        let wired = p.wired &* pageSize
        let compressed = p.compressed &* pageSize
        let app = used > wired &+ compressed ? used - wired - compressed : 0
        return MemoryUsage(total: total, used: used, app: app, wired: wired, compressed: compressed,
                           free: total - used, swapUsed: swapUsed, pressure: MemoryPressure(level: pressureLevel),
                           pressurePercent: memoryLevel.flatMap { (0...100).contains($0) ? 100 - $0 : nil })
    }

    /// Binary units like Activity Monitor: "12.98 GB", "668.5 MB", "495 MB", "512 KB".
    public static func format(bytes: UInt64) -> String {
        let b = Double(bytes)
        let kb = 1024.0, mb = kb * 1024, gb = mb * 1024
        if b >= gb { return String(format: "%.2f GB", b / gb) }
        if b >= mb {
            let s = String(format: "%.1f", b / mb)
            return (s.hasSuffix(".0") ? String(s.dropLast(2)) : s) + " MB"
        }
        return String(format: "%.0f KB", b / kb)
    }

    /// "Pressure Normal · 13.0 / 16 GB" for the popover's Memory card.
    public static func summary(_ usage: MemoryUsage) -> String {
        let gb = 1024.0 * 1024 * 1024
        return String(format: "Pressure %@ · %.1f / %.0f GB", usage.pressure.label, Double(usage.used) / gb, Double(usage.total) / gb)
    }
}
