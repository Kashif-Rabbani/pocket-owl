// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Nook.
/// DispatchTimeExtension.swift

import Cocoa
import Foundation

extension DispatchTime {
    var uptimeMilliseconds: UInt64 { uptimeNanoseconds / 1_000_000 }
}
