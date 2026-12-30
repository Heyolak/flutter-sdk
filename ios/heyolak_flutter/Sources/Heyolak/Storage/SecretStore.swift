import Foundation
import Security

/// The attested key and the token it gave.
struct Secrets: Codable, Equatable, Sendable {
    /// The installation that wrote this; see `InstallState.marker`.
    var marker: String
    var key: Key?
    var credential: Credential?

    struct Key: Codable, Equatable, Sendable {
        var id: String
        /// Apple attests a key once. Until then it can only be attested, after that only used.
        var isAttested: Bool
    }
}

protocol SecretStore: Sendable {
    func load() -> Secrets?
    func save(_ secrets: Secrets)
}

/// One Keychain item. It never leaves this device.
struct KeychainStore: SecretStore {
    private static let service = "app.heyolak.sdk"
    let account: String

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service, kSecAttrAccount: account]
    }

    func load() -> Secrets? {
        var item: CFTypeRef?
        let search = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(Secrets.self, from: data)
    }

    func save(_ secrets: Secrets) {
        guard let data = try? JSONEncoder().encode(secrets) else { return }
        let values: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil)
        }
        if status != errSecSuccess { Log.error("The Keychain refused to save (\(status)). The next launch signs in again.") }
    }
}
