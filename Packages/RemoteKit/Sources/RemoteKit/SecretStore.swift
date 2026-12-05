import Foundation
import Security

/// Where pairing secrets live. Production uses the Keychain; tests use memory.
public protocol SecretStore: Sendable {
    func read(_ account: String) -> Data?
    func write(_ data: Data, account: String) throws
    func delete(_ account: String)
}

public struct KeychainError: Error, Equatable {
    public let status: OSStatus
}

/// Generic-password items scoped by `service`. On macOS this is the login keychain (no
/// entitlement needed for a non-sandboxed app); on iOS the app's own keychain, readable
/// only after first unlock and never synced or backed up.
public struct KeychainSecretStore: SecretStore {
    public let service: String
    /// A Keychain access group shared with the app's extensions (`TEAMID.name`, listed under
    /// keychain-access-groups in every target's entitlements). nil = the app's own group.
    public let accessGroup: String?

    public init(service: String, accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    private func baseQuery(_ account: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        return query
    }

    /// Moves `account` into `accessGroup` if it is only in another group the app can read (where
    /// builds before the extensions saved it). Safe to call on every launch.
    public func adoptFromOtherGroups(_ account: String) {
        guard let accessGroup, read(account) == nil else { return }
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let item = result as? [String: Any],
              let data = item[kSecValueData as String] as? Data,
              let oldGroup = item[kSecAttrAccessGroup as String] as? String,
              oldGroup != accessGroup,
              (try? write(data, account: account)) != nil
        else { return }
        query = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: oldGroup,
        ]
        SecItemDelete(query as CFDictionary)
    }

    public func read(_ account: String) -> Data? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    public func write(_ data: Data, account: String) throws {
        let update = [kSecValueData as String: data]
        var status = SecItemUpdate(baseQuery(account) as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = baseQuery(account)
            add[kSecValueData as String] = data
            #if os(iOS)
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            #endif
            status = SecItemAdd(add as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }

    public func delete(_ account: String) {
        SecItemDelete(baseQuery(account) as CFDictionary)
    }
}

public final class InMemorySecretStore: SecretStore, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: Data] = [:]

    public init() {}

    public func read(_ account: String) -> Data? {
        lock.withLock { items[account] }
    }

    public func write(_ data: Data, account: String) throws {
        lock.withLock { items[account] = data }
    }

    public func delete(_ account: String) {
        lock.withLock { items[account] = nil }
    }
}
