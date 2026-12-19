// SPDX-License-Identifier: GPL-3.0-or-later
import ServiceManagement

/// Login item via `SMAppService.mainApp` (no helper, no daemon).
@MainActor
public enum LaunchAtLogin {
    public static var status: SMAppService.Status { SMAppService.mainApp.status }

    public static var isEnabled: Bool { status == .enabled }

    public static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }
}
