// SPDX-License-Identifier: GPL-3.0-or-later
// Stub facade created by T0. Signatures are frozen (PLAN.md section 1); T6 fills the bodies.
import AppKit
import NookCore
import SwiftUI

@MainActor
public final class ClipboardFeature {
    public static let shared = ClipboardFeature()

    private init() {}

    public func start() {}

    public func prepareForQuit() {}

    public func settingsView() -> AnyView { AnyView(EmptyView()) }
}
