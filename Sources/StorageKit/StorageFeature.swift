// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import NookCore
import SwiftUI

@MainActor
public final class StorageFeature {
    public static let shared = StorageFeature()

    private var analyzer: AnalyzerWindowController?

    private init() {}

    /// Card + "Analyze storage" (opens its own window).
    public func diskCardView() -> AnyView {
        AnyView(DiskCard { [weak self] in self?.openAnalyzer() })
    }

    func openAnalyzer() {
        let controller = analyzer ?? AnalyzerWindowController()
        analyzer = controller
        controller.show()
    }
}
