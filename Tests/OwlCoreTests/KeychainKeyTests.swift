// SPDX-License-Identifier: GPL-3.0-or-later
// Never touches the real Keychain: only the query dictionaries are inspected.
import Security
import XCTest
@testable import OwlCore

final class KeychainKeyTests: XCTestCase {
    func testAddQueryAttributes() throws {
        let secret = Data(repeating: 7, count: 32)
        let q = KeychainKeyProvider.addQuery(secret: secret)
        XCTAssertEqual(q[kSecClass as String] as? String, kSecClassGenericPassword as String)
        XCTAssertEqual(q[kSecAttrService as String] as? String, "io.github.kashif-rabbani.PocketOwl.clipboard")
        XCTAssertEqual(q[kSecAttrAccessible as String] as? String, kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String)
        XCTAssertEqual(q[kSecAttrSynchronizable as String] as? Bool, false)
        XCTAssertEqual(q[kSecValueData as String] as? Data, secret)
    }

    func testLookupIsScopedToServiceAndNeverSynchronizable() {
        let q = KeychainKeyProvider.baseQuery
        XCTAssertEqual(q[kSecAttrService as String] as? String, KeychainKeyProvider.service)
        XCTAssertEqual(q[kSecAttrAccount as String] as? String, KeychainKeyProvider.account)
        XCTAssertEqual(q[kSecAttrSynchronizable as String] as? Bool, false)
    }

    func testStaticProviderIsStable() throws {
        let provider = StaticKeyProvider()
        let a = try provider.key().withUnsafeBytes { Data($0) }
        let b = try provider.key().withUnsafeBytes { Data($0) }
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.count, 32)
    }
}
