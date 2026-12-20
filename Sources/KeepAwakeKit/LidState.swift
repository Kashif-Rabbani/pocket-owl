// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modified for Pocket Owl, 2026: only `lidClosed()` from BrightnessService.

import IOKit

enum LidState {
    /// IORegistry `AppleClamshellState` on `IOPMrootDomain`. nil when unreadable
    /// (no lid, or the property is missing).
    static func lidClosed() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault,
                                                  IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString,
                                              kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
    }
}
