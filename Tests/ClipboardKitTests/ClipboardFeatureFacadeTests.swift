// SPDX-License-Identifier: GPL-3.0-or-later
// Placeholder from T0; T5 owns this file and replaces it with real coverage.
import XCTest
@testable import ClipboardKit

@MainActor
final class ClipboardFeatureFacadeTests: XCTestCase {
    func testSharedInstanceIsSingleton() {
        XCTAssertTrue(ClipboardFeature.shared === ClipboardFeature.shared)
    }
}
