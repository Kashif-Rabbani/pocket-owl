// SPDX-License-Identifier: GPL-3.0-or-later
import CryptoKit
import Foundation

public enum SecureStoreError: Error, Equatable {
    case badFormat
    case unsupportedVersion(UInt8)
}

/// AES-GCM sealing for data at rest. Layout: 1-byte version, then nonce + ciphertext + tag.
public struct SecureStore: Sendable {
    public static let version: UInt8 = 1
    private let provider: any KeyProvider

    public init(provider: any KeyProvider) {
        self.provider = provider
    }

    public func seal(_ plaintext: Data) throws -> Data {
        let box = try AES.GCM.seal(plaintext, using: provider.key())
        guard let combined = box.combined else { throw SecureStoreError.badFormat }
        return Data([Self.version]) + combined
    }

    /// Throws on wrong key, tampering, truncation, or unknown version.
    public func open(_ sealed: Data) throws -> Data {
        guard let version = sealed.first else { throw SecureStoreError.badFormat }
        guard version == Self.version else { throw SecureStoreError.unsupportedVersion(version) }
        let body = sealed.dropFirst()
        guard body.count >= 12 + 16 else { throw SecureStoreError.badFormat }
        let box = try AES.GCM.SealedBox(combined: body)
        return try AES.GCM.open(box, using: provider.key())
    }

    /// Seals `plaintext` and writes it atomically to `url`, then sets mode 0600.
    /// Put `url` in a 0700 directory (see `PrivateFiles`).
    public func write(_ plaintext: Data, to url: URL) throws {
        try seal(plaintext).write(to: url, options: .atomic)
        try PrivateFiles.setMode(0o600, url)
    }

    /// See `KeyProvider.rotate()`.
    public func rotateKey() throws {
        try provider.rotate()
    }

    /// Reads and opens a file written by `write(_:to:)`.
    public func read(from url: URL) throws -> Data {
        try open(Data(contentsOf: url))
    }
}
