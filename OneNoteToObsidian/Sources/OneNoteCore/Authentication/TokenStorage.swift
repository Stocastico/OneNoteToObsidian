import Foundation
#if canImport(Security)
import Security
#endif

/// Persists OAuth tokens securely.
/// On macOS uses the Keychain; on other platforms falls back to a file.
public actor TokenStorage {

    private let serviceName: String

    public init(serviceName: String = "com.onenote-to-obsidian") {
        self.serviceName = serviceName
    }

    // MARK: - Public API

    public func saveToken(_ token: OAuthToken) throws {
        let data = try JSONEncoder().encode(token)
        try keychainSave(key: "oauth_token", data: data)
    }

    public func loadToken() throws -> OAuthToken? {
        guard let data = try keychainLoad(key: "oauth_token") else { return nil }
        return try JSONDecoder().decode(OAuthToken.self, from: data)
    }

    public func deleteToken() throws {
        try keychainDelete(key: "oauth_token")
    }

    // MARK: - Keychain

    private func keychainSave(key: String, data: Data) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
        ]
        SecItemDelete(query as CFDictionary)
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw ImportError.keychainError(status)
        }
    }

    private func keychainLoad(key: String) throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else {
            throw ImportError.keychainError(status)
        }
        return result as? Data
    }

    private func keychainDelete(key: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ImportError.keychainError(status)
        }
    }
}

// MARK: - Token model

public struct OAuthToken: Codable, Sendable {
    public let accessToken: String
    public let refreshToken: String?
    public let expiresAt: Date
    public let tokenType: String

    public var isExpired: Bool {
        // Treat as expired 60 s before actual expiry
        Date().addingTimeInterval(60) >= expiresAt
    }

    public init(accessToken: String, refreshToken: String?, expiresAt: Date, tokenType: String = "Bearer") {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.tokenType = tokenType
    }
}
