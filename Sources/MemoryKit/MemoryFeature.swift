// SPDX-License-Identifier: GPL-3.0-or-later
// Stub facade created by T0. Signatures are frozen (PLAN.md section 1); T3 fills the bodies.
import AppKit
import NookCore

@MainActor
public final class MemoryFeature {
    public static let shared = MemoryFeature()

    private init() {}

    /// Owns status item #2 and its popover.
    public func start() {}
}
