// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modified for Pocket Owl, 2026: `SystemInfo.batterySnapshot` and the battery-protection
// check from KeepAwakeManager; IOPS only.

import Foundation
import IOKit.ps

struct BatteryInfo: Equatable {
    let percent: Int
    let isCharging: Bool
    let isOnBattery: Bool
    /// Read from the power source state rather than taken as the opposite of
    /// `isOnBattery`: a description that omits the key answers neither.
    let isOnExternalPower: Bool
}

enum Battery {
    /// The internal battery, or nil on a Mac without one.
    static func snapshot() -> BatteryInfo? {
        guard let blobRef = IOPSCopyPowerSourcesInfo() else { return nil }
        let blob = blobRef.takeRetainedValue()
        guard let listRef = IOPSCopyPowerSourcesList(blob) else { return nil }
        let list = listRef.takeRetainedValue() as [AnyObject]
        for source in list {
            guard let descRef = IOPSGetPowerSourceDescription(blob, source),
                  let desc = descRef.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }
            return info(fromDescription: desc)
        }
        return nil
    }

    /// Parses one IOPS power source description (untrusted values, clamped).
    static func info(fromDescription desc: [String: Any]) -> BatteryInfo {
        let current = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
        let max = desc[kIOPSMaxCapacityKey] as? Int ?? 100
        let raw = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
        let state = desc[kIOPSPowerSourceStateKey] as? String ?? ""
        return BatteryInfo(percent: min(Swift.max(raw, 0), 100),
                           isCharging: desc[kIOPSIsChargingKey] as? Bool ?? false,
                           isOnBattery: state == kIOPSBatteryPowerValue,
                           isOnExternalPower: state == kIOPSACPowerValue)
    }

    /// The battery level while battery protection would end any session at once
    /// (on battery, at or below the cutoff); nil when a session can run.
    /// `limit` 0 means "never".
    static func protectionPercent(limit: Int, battery: BatteryInfo?) -> Int? {
        guard limit > 0,
              let battery,
              battery.isOnBattery,
              battery.percent <= limit else { return nil }
        return battery.percent
    }
}
