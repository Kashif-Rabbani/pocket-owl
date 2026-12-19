// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

/// One tab of the settings window, contributed by a feature module.
public struct SettingsTab {
    public let title: String
    /// SF Symbol name.
    public let symbol: String
    public let makeViewController: @MainActor () -> NSViewController

    public init(title: String, symbol: String, makeViewController: @escaping @MainActor () -> NSViewController) {
        self.title = title
        self.symbol = symbol
        self.makeViewController = makeViewController
    }
}
