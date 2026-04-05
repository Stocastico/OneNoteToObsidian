import Foundation
#if canImport(AuthenticationServices)
import AuthenticationServices
#endif

// MARK: - Configuration

public struct AzureADConfig: Sendable {
    /// Azure AD Application (client) ID
    public let clientID: String
    /// OAuth2 redirect URI registered in Azure portal
    public let redirectURI: String
    /// OAuth2 scopes to request
    public let scopes: [String]
    /// Tenant (use "common" for multi-tenant / personal accounts)
    public let tenant: String

    public init(
        clientID: String,
        redirectURI: String = "msauth.com.onenote-to-obsidian://auth",
        scopes: [String] = ["https://graph.microsoft.com/Notes.Read",
                            "https://graph.microsoft.com/User.Read",
                            "offline_access"],
        tenant: String = "common"
    ) {
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.scopes = scopes
        self.tenant = tenant
    }

    var authorizationURL: URL {
        var components = URLComponents(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "response_mode", value: "query"),
        ]
        return components.url!
    }

    var tokenURL: URL {
        URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/token")!
    }
}

// MARK: - PKCE helper

public struct PKCEPair: Sendable {
    public let codeVerifier: String
    public let codeChallenge: String

    public static func generate() -> PKCEPair {
        // 32 random bytes → 43-char base64url verifier
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")

        // SHA-256 of verifier → base64url challenge
        var digest = [UInt8](repeating: 0, count: 32)
        let verifierData = Data(verifier.utf8)
        verifierData.withUnsafeBytes { ptr in
            _ = CC_SHA256(ptr.baseAddress, CC_LONG(verifierData.count), &digest)
        }
        let challenge = Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")

        return PKCEPair(codeVerifier: verifier, codeChallenge: challenge)
    }
}

// CommonCrypto is available on Apple platforms
import CommonCrypto

// MARK: - Token exchange

public actor OAuthManager {

    public let config: AzureADConfig
    private let storage: TokenStorage
    private let session: URLSession

    public init(config: AzureADConfig, storage: TokenStorage = TokenStorage(), session: URLSession = .shared) {
        self.config = config
        self.storage = storage
        self.session = session
    }

    // MARK: - Token management

    /// Returns a valid access token, refreshing if necessary.
    public func validAccessToken() async throws -> String {
        if let token = try await storage.loadToken() {
            if !token.isExpired {
                return token.accessToken
            }
            if let refreshToken = token.refreshToken {
                let refreshed = try await refreshAccessToken(refreshToken)
                try await storage.saveToken(refreshed)
                return refreshed.accessToken
            }
        }
        throw AuthError.notAuthenticated
    }

    /// Saves a token obtained from the authorization code flow.
    public func handleAuthorizationCode(_ code: String, codeVerifier: String) async throws -> OAuthToken {
        let token = try await exchangeCodeForToken(code: code, codeVerifier: codeVerifier)
        try await storage.saveToken(token)
        return token
    }

    public func signOut() async throws {
        try await storage.deleteToken()
    }

    public func isAuthenticated() async -> Bool {
        (try? await storage.loadToken()) != nil
    }

    // MARK: - Private network calls

    private func exchangeCodeForToken(code: String, codeVerifier: String) async throws -> OAuthToken {
        var request = URLRequest(url: config.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "client_id": config.clientID,
            "code": code,
            "redirect_uri": config.redirectURI,
            "grant_type": "authorization_code",
            "code_verifier": codeVerifier,
            "scope": config.scopes.joined(separator: " "),
        ]
        request.httpBody = params
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        return try await performTokenRequest(request)
    }

    private func refreshAccessToken(_ refreshToken: String) async throws -> OAuthToken {
        var request = URLRequest(url: config.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "client_id": config.clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token",
            "scope": config.scopes.joined(separator: " "),
        ]
        request.httpBody = params
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        return try await performTokenRequest(request)
    }

    private func performTokenRequest(_ request: URLRequest) async throws -> OAuthToken {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AuthError.tokenExchangeFailed((response as? HTTPURLResponse)?.statusCode ?? 0)
        }

        struct TokenResponse: Decodable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Int
            let token_type: String
        }
        let decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        let expiresAt = Date().addingTimeInterval(TimeInterval(decoded.expires_in))
        return OAuthToken(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: expiresAt,
            tokenType: decoded.token_type
        )
    }
}

// MARK: - Errors

public enum AuthError: LocalizedError, Sendable {
    case notAuthenticated
    case tokenExchangeFailed(Int)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .notAuthenticated: return "Not authenticated. Please sign in first."
        case .tokenExchangeFailed(let code): return "Token exchange failed with HTTP \(code)"
        case .cancelled: return "Authentication was cancelled"
        }
    }
}
