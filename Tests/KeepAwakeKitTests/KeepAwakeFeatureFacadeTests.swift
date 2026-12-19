// SPDX-License-Identifier: GPL-3.0-or-later
// Placeholder from T0; T2 owns this file and replaces it with real coverage.
import XCTest
@testable import KeepAwakeKit

@MainActor
final class KeepAwakeFeatureFacadeTests: XCTestCase {
    func testActiveIconIsNilWhileIdle() {
        // Contract: activeIcon == nil means idle; nothing has started in tests.
        XCTAssertNil(KeepAwakeFeature.shared.activeIcon)
    }
}
