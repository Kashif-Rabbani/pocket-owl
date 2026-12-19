// SPDX-License-Identifier: GPL-3.0-or-later
// Placeholder from T0; T3 owns this file and replaces it with real coverage.
import XCTest
@testable import MemoryKit

@MainActor
final class MemoryFeatureFacadeTests: XCTestCase {
    func testSharedInstanceIsSingleton() {
        XCTAssertTrue(MemoryFeature.shared === MemoryFeature.shared)
    }
}
