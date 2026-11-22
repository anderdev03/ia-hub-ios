#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import Security
import FinanceKit

enum KeychainStore {
    private static let service = "dev.iahub.finance"

    static func save<T: Encodable>(_ value: T, account: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let base = query(account)
        SecItemDelete(base as CFDictionary)
        var item = base
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    static func load<T: Decodable>(_ type: T.Type, account: String) -> T? {
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data
        else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func clear(account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

enum CredentialStore {
    private static let account = "credentials"

    static func save(_ credentials: Credentials) { KeychainStore.save(credentials, account: account) }
    static func load() -> Credentials? { KeychainStore.load(Credentials.self, account: account) }
    static func clear() { KeychainStore.clear(account: account) }
}

struct SavedSession: Codable {
    let accessToken: String
    let user: FinanceUser
}

enum SessionStore {
    private static let account = "session"

    static func save(_ session: SavedSession) { KeychainStore.save(session, account: account) }
    static func load() -> SavedSession? { KeychainStore.load(SavedSession.self, account: account) }
    static func clear() { KeychainStore.clear(account: account) }
}
#endif
