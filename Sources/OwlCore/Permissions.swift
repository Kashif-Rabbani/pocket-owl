// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import ApplicationServices

/// Accessibility permission helpers.
@MainActor
public enum Permissions {
    public static var accessibilityTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt if not yet trusted. Returns the current trust state.
    @discardableResult
    public static func requestAccessibility() -> Bool {
        // Literal value of kAXTrustedCheckOptionPrompt (avoids a non-Sendable global).
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private static var pollTimer: Timer?
    private static var waiters: [@MainActor () -> Void] = []

    /// Calls `granted` once Accessibility is trusted (immediately if it already is). Polls every 1 s.
    public static func whenAccessibilityGranted(_ granted: @escaping @MainActor () -> Void) {
        if accessibilityTrusted {
            granted()
            return
        }
        waiters.append(granted)
        guard pollTimer == nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated {
                guard accessibilityTrusted else { return }
                pollTimer?.invalidate()
                pollTimer = nil
                let pending = waiters
                waiters = []
                pending.forEach { $0() }
            }
        }
    }

    public static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
