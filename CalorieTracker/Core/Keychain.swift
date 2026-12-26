import Foundation
import Security

/// Keeps the API key in the device Keychain, never in the project or in backups to other devices.
enum Keychain {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "CalorieTracker",
        kSecAttrAccount as String: "claude-api-key",
    ]

    static var apiKey: String {
        var result: CFTypeRef?
        let lookup = query.merging([kSecReturnData as String: true]) { $1 }
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Saves the key, or removes it when empty. Returns false if the Keychain refused.
    @discardableResult
    static func save(_ key: String) -> Bool {
        let removed = SecItemDelete(query as CFDictionary)
        guard !key.isEmpty else { return removed == errSecSuccess || removed == errSecItemNotFound }
        let item = query.merging([
            kSecValueData as String: Data(key.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}
