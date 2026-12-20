// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Pocket Owl.
/// ActiveSideSplitRatios.swift
// Pocket Owl: the per-screen ratio memory only served cooperative corner resize (dropped),
// so only the configured split ratios remain.

import Cocoa
import Foundation

final class ActiveSideSplitRatios {

    static let shared = ActiveSideSplitRatios()

    private init() {}

    func horizontalRatio(for screenFrame: CGRect) -> Float {
        Defaults.horizontalSplitRatio.value / 100.0
    }

    func verticalRatio(for screenFrame: CGRect) -> Float {
        Defaults.verticalSplitRatio.value / 100.0
    }
}
