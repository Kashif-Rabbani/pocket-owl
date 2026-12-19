// SPDX-License-Identifier: GPL-3.0-or-later
// Placeholder from T0; T1 owns this file and replaces it with real coverage.
import NookCore
import XCTest
@testable import WindowKit

@MainActor
final class WindowFeatureFacadeTests: XCTestCase {
    func testSettingsTabTitlesAreUniqueAndNamed() {
        let tabs = WindowFeature.shared.settingsTabs()
        XCTAssertEqual(Set(tabs.map(\.title)).count, tabs.count)
        XCTAssertFalse(tabs.contains { $0.title.isEmpty || $0.symbol.isEmpty })
    }
}
