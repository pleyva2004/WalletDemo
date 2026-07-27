import Foundation

/// Writes/removes the resale token in the same Keychain slot the C5 client reads
/// (`UCPAuth.service` / `UCPAuth.account`). Reading delegates to the existing
/// `UCPAuth.readKeychainToken()` — so **UCPClient.swift is untouched this phase** and
/// picks up whatever is stored here via the unchanged C5 fallback rule.
enum KeychainStore {
    private static var service: String { UCPAuth.service }
    private static var account: String { UCPAuth.account }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    @discardableResult
    static func store(token: String) -> Bool {
        SecItemDelete(baseQuery as CFDictionary)   // replace any existing value
        var add = baseQuery
        add[kSecValueData as String] = Data(token.utf8)
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> String? { UCPAuth.readKeychainToken() }

    @discardableResult
    static func delete() -> Bool {
        let status = SecItemDelete(baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    static func hasToken() -> Bool { read() != nil }
}
