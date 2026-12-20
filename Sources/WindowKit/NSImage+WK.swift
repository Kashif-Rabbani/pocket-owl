// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

extension NSImage {
    /// Optional asset lookup from Bundle.main's Assets.car. Under `swift test` there is no
    /// asset catalog, so this returns an empty image instead of trapping.
    static func wk(_ name: String) -> NSImage {
        NSImage(named: name) ?? NSImage(size: NSSize(width: 21, height: 14))
    }
}
