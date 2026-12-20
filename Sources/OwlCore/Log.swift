// SPDX-License-Identifier: GPL-3.0-or-later
import os

/// Logging entry point. Interpolate every dynamic value with `privacy: .private`.
public enum Log {
    public static let subsystem = "io.github.kashif-rabbani.PocketOwl"

    public static func make(_ category: String) -> Logger {
        Logger(subsystem: subsystem, category: category)
    }
}
