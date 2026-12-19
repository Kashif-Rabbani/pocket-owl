// SPDX-License-Identifier: GPL-3.0-or-later
// Stub facade created by T0. Signatures are frozen (PLAN.md section 1); T4 fills the bodies.
import AppKit
import NookCore
import SwiftUI

@MainActor
public final class StorageFeature {
    public static let shared = StorageFeature()

    private init() {}

    /// Card + "Analyze storage" (opens its own window).
    public func diskCardView() -> AnyView { AnyView(EmptyView()) }
}
