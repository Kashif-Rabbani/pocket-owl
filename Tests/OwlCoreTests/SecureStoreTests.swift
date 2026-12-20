// SPDX-License-Identifier: GPL-3.0-or-later
import CryptoKit
import XCTest
@testable import OwlCore

final class SecureStoreTests: XCTestCase {
    let store = SecureStore(provider: StaticKeyProvider())
    let plaintext = Data("correct horse battery staple".utf8)

    func testSealOpenRoundTrip() throws {
        let sealed = try store.seal(plaintext)
        XCTAssertEqual(sealed.first, SecureStore.version)
        XCTAssertEqual(sealed.count, 1 + 12 + plaintext.count + 16)
        XCTAssertNil(sealed.range(of: plaintext))
        XCTAssertEqual(try store.open(sealed), plaintext)
    }

    func testNonceDiffersPerSeal() throws {
        let a = try store.seal(plaintext)
        let b = try store.seal(plaintext)
        XCTAssertNotEqual(a, b)
        XCTAssertNotEqual(a[1..<13], b[1..<13])
    }

    func testTamperedCiphertextThrows() throws {
        var sealed = try store.seal(plaintext)
        for index in [1, 13, sealed.count - 1] { // nonce, body, tag
            var copy = sealed
            copy[index] ^= 0x01
            XCTAssertThrowsError(try store.open(copy), "byte \(index)")
        }
        sealed.removeLast()
        XCTAssertThrowsError(try store.open(sealed))
    }

    func testWrongKeyThrows() throws {
        let sealed = try store.seal(plaintext)
        let other = SecureStore(provider: StaticKeyProvider())
        XCTAssertThrowsError(try other.open(sealed))
    }

    func testBadFormatAndVersion() throws {
        XCTAssertThrowsError(try store.open(Data())) { XCTAssertEqual($0 as? SecureStoreError, .badFormat) }
        XCTAssertThrowsError(try store.open(Data([1, 2, 3]))) { XCTAssertEqual($0 as? SecureStoreError, .badFormat) }
        var sealed = try store.seal(plaintext)
        sealed[0] = 2
        XCTAssertThrowsError(try store.open(sealed)) { XCTAssertEqual($0 as? SecureStoreError, .unsupportedVersion(2)) }
    }

    func testWriteIsSealedAnd0600() throws {
        let dir = try PrivateFiles.ensurePrivate(FileManager.default.temporaryDirectory
            .appendingPathComponent("pocketowl-test-\(UUID().uuidString)"))
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("index.bin")
        try store.write(plaintext, to: file)
        XCTAssertEqual(try PrivateFiles.mode(of: file), 0o600)
        let onDisk = try Data(contentsOf: file)
        XCTAssertNil(onDisk.range(of: plaintext))
        XCTAssertEqual(try store.read(from: file), plaintext)
        // Overwrite keeps 0600.
        try store.write(Data("second".utf8), to: file)
        XCTAssertEqual(try PrivateFiles.mode(of: file), 0o600)
        XCTAssertEqual(try store.read(from: file), Data("second".utf8))
    }
}
