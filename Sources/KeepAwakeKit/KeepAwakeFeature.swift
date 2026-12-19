// SPDX-License-Identifier: GPL-3.0-or-later
// Stub facade created by T0. Signatures are frozen (PLAN.md section 1); T2 fills the bodies.
import AppKit
import Combine
import NookCore
import SwiftUI

@MainActor
public final class KeepAwakeFeature: ObservableObject {
    public static let shared = KeepAwakeFeature()

    /// nil = idle; tinted image when active.
    @Published public private(set) var activeIcon: NSImage?

    private init() {}

    public func start() {}

    public func prepareForQuit() {}

    public func panelView() -> AnyView { AnyView(EmptyView()) }

    public func settingsView() -> AnyView { AnyView(EmptyView()) }
}
