// SPDX-License-Identifier: GPL-3.0-or-later
// Placeholder from T0; T4 owns this file and replaces it with real coverage.
import XCTest
@testable import StorageKit

@MainActor
final class StorageFeatureFacadeTests: XCTestCase {
    func testSharedInstanceIsSingleton() {
        XCTAssertTrue(StorageFeature.shared === StorageFeature.shared)
    }
}
