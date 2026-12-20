// SPDX-License-Identifier: GPL-3.0-or-later
// Derived from vorssaint-utils (GPL-3.0-or-later): capacity formulas only
// (Services/Metrics/DiskSupport.swift). Rewritten for Pocket Owl, 2026.
import Foundation

public struct DiskCapacity: Sendable, Equatable {
    public var name: String
    public var total: Int64
    /// Free space for important use (includes purgeable space; what Finder calls Available).
    public var importantFree: Int64
    /// Raw free blocks on the volume.
    public var rawFree: Int64

    public init(name: String, total: Int64, importantFree: Int64, rawFree: Int64) {
        self.name = name
        self.total = max(0, total)
        self.importantFree = importantFree
        self.rawFree = rawFree
    }

    public var available: Int64 { min(total, max(0, importantFree)) }
    public var purgeable: Int64 { max(0, importantFree - rawFree) }
    public var used: Int64 { max(0, total - available) }
    public var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    /// Reads the volume holding `volume` (default: the boot volume).
    public static func read(volume: URL = URL(fileURLWithPath: "/")) -> DiskCapacity? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
                                         .volumeAvailableCapacityKey, .volumeNameKey]
        guard let v = try? volume.resourceValues(forKeys: keys), let total = v.volumeTotalCapacity, total > 0 else {
            return nil
        }
        let raw = Int64(v.volumeAvailableCapacity ?? 0)
        return DiskCapacity(name: v.volumeName ?? "Disk", total: Int64(total),
                            importantFree: v.volumeAvailableCapacityForImportantUsage ?? raw, rawFree: raw)
    }
}
