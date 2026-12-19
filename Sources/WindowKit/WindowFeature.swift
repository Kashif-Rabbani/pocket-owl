// SPDX-License-Identifier: GPL-3.0-or-later
// Stub facade created by T0. Signatures are frozen (PLAN.md section 1); T1 fills the bodies.
import AppKit
import NookCore

@MainActor
public final class WindowFeature {
    public static let shared = WindowFeature()

    private init() {}

    public func start() {}

    public func stop() {}

    /// Shortcuts, Snap Areas, Behavior, Window Settings.
    public func settingsTabs() -> [SettingsTab] { [] }
}
