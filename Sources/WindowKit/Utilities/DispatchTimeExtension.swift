// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Pocket Owl.
/// DispatchTimeExtension.swift

import Cocoa
import Foundation

extension DispatchTime {
    var uptimeMilliseconds: UInt64 { uptimeNanoseconds / 1_000_000 }
}
