// SPDX-License-Identifier: GPL-3.0-or-later
// Replaces Rectangle's Logger (log viewer window). Forwards to OwlCore's os.Logger.
import Cocoa
import OwlCore
import os

enum WKLog {
    /// Gates log lines that are costly to build. Off: there is no log viewer in Pocket Owl.
    static var logging = false

    private static let logger = Log.make("window")

    /// Debug level, private: messages can hold app names and window frames.
    static func log(_ string: String) {
        logger.debug("\(string, privacy: .private)")
    }
}
