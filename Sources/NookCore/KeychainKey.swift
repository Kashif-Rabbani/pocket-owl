// SPDX-License-Identifier: GPL-3.0-or-later
import CryptoKit
import Foundation
import Security

/// Supplies the symmetric key for `SecureStore`.
public protocol KeyProvider: Sendable {
    func key() throws -> SymmetricKey
}

/// Fixed key, for tests.
public struct StaticKeyProvider: KeyProvider {
    private let symmetricKey: SymmetricKey

    public init(key: SymmetricKey = SymmetricKey(size: .bits256)) {
        symmetricKey = key
    }

    public func key() throws -> SymmetricKey { symmetricKey }
}

public enum KeychainKeyError: Error, Equatable {
    case keychain(OSStatus)
    case randomFailed
    case badKey
}

/// The only Keychain user. 32 random bytes stored as a generic password in the login
/// Keychain, this device only, never synchronized. Created on first use, then cached.
public final class KeychainKeyProvider: KeyProvider, @unchecked Sendable {
    public static let service = "app.nook.Nook.clipboard"
    public static let account = "history-key"

    private let lock = NSLock()
    private var cached: SymmetricKey?

    public init() {}

    public func key() throws -> SymmetricKey {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let bytes = try readKey() ?? createKey()
        guard bytes.count == 32 else { throw KeychainKeyError.badKey }
        let key = SymmetricKey(data: bytes)
        cached = key
        return key
    }

    static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }

    static func addQuery(secret: Data) -> [String: Any] {
        var query = baseQuery
        query[kSecValueData as String] = secret
        query[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        query[kSecAttrLabel as String] = "Nook clipboard history key"
        return query
    }

    private func readKey() throws -> Data? {
        var query = Self.baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess: return result as? Data
        case errSecItemNotFound: return nil
        default: throw KeychainKeyError.keychain(status)
        }
    }

    private func createKey() throws -> Data {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw KeychainKeyError.randomFailed
        }
        let secret = Data(bytes)
        let status = SecItemAdd(Self.addQuery(secret: secret) as CFDictionary, nil)
        switch status {
        case errSecSuccess: return secret
        case errSecDuplicateItem:
            guard let existing = try readKey() else { throw KeychainKeyError.keychain(status) }
            return existing
        default: throw KeychainKeyError.keychain(status)
        }
    }
}
