import Foundation
import Security

enum KeychainStore {
    private static let service = "com.lunatech.smssender.credentials"
    private static let apiKeyAccount = "esms_api_key"
    private static let githubTokenAccount = "github_sync_token"

    static func saveAPIKey(_ value: String) {
        save(value, account: apiKeyAccount)
    }

    static func loadAPIKey() -> String {
        let stored = load(account: apiKeyAccount)
        if !stored.isEmpty {
            return stored
        }

        if let bundled = Bundle.main.object(forInfoDictionaryKey: "ESMS_API_KEY") as? String {
            let clean = bundled.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty && !clean.contains("$(") {
                return clean
            }
        }

        return ""
    }

    static func deleteAPIKey() {
        delete(account: apiKeyAccount)
    }

    static func saveGitHubToken(_ value: String) {
        save(value, account: githubTokenAccount)
    }

    static func loadGitHubToken() -> String {
        load(account: githubTokenAccount)
    }

    static func deleteGitHubToken() {
        delete(account: githubTokenAccount)
    }

    private static func save(_ value: String, account: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            delete(account: account)
            return
        }

        let data = Data(trimmed.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(addQuery as CFDictionary, nil)
    }

    private static func load(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess,
           let data = item as? Data,
           let stored = String(data: data, encoding: .utf8),
           !stored.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return stored
        }
        return ""
    }

    private static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
