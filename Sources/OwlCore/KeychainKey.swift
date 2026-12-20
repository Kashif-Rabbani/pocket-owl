// SPDX-License-Identifier: GPL-3.0-or-later
import CryptoKit
import Foundation
import Security

/// Supplies the symmetric key for `SecureStore`.
public protocol KeyProvider: Sendable {
    func key() throws -> SymmetricKey
    /// Replaces the key with a fresh random one. Everything sealed under the old key becomes unreadable.
    func rotate() throws
}

extension KeyProvider {
    public func rotate() throws {}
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
/// An item Pocket Owl finds is not proof Pocket Owl made it: callers `rotate()` whenever no existing
/// data proves the key (see `ClipboardStore.load`), and `createKey` never adopts a duplicate.
public final class KeychainKeyProvider: KeyProvider, @unchecked Sendable {
    public static let service = "io.github.kashif-rabbani.PocketOwl.clipboard"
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

    static var baseQuery: [String: Any] { query(service: service) }

    static func query(service: String) -> [String: Any] {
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
        query[kSecAttrLabel as String] = "Pocket Owl clipboard history key"
        return query
    }

    private func readKey() throws -> Data? { try Self.read(Self.baseQuery) }

    /// One-time move of the key from the app's former Keychain service (the app was renamed).
    /// Copies it only while no current item exists, then deletes the old item. Reading the old
    /// item may show a one-time Keychain prompt. Returns true when a key was moved.
    // ponytail: rename migration; delete once no install predates the rename.
    @discardableResult
    public static func migrateLegacyKey(fromService old: String) -> Bool {
        guard let secret = try? read(query(service: old)), secret.count == 32 else { return false }
        do { guard try read(baseQuery) == nil else { return false } } catch { return false }
        guard SecItemAdd(addQuery(secret: secret) as CFDictionary, nil) == errSecSuccess else { return false }
        SecItemDelete(query(service: old) as CFDictionary)
        return true
    }

    private static func read(_ base: [String: Any]) throws -> Data? {
        var query = base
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

    /// Deletes any item under this service/account, whoever made it, then creates a fresh key.
    public func rotate() throws {
        lock.lock()
        defer { lock.unlock() }
        cached = nil
        // Legacy keychains may delete one match per call. Leftovers make createKey fail, never adopt.
        for _ in 0..<8 {
            let status = SecItemDelete(Self.baseQuery as CFDictionary)
            if status == errSecItemNotFound { break }
            guard status == errSecSuccess else { throw KeychainKeyError.keychain(status) }
        }
        cached = SymmetricKey(data: try createKey())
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
        // An item appeared after our read missed it: not ours, never adopt it.
        default: throw KeychainKeyError.keychain(status)
        }
    }
}
