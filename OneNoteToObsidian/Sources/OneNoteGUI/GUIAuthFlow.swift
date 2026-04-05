import Foundation
import AuthenticationServices
import OneNoteCore

/// Drives the OAuth2 PKCE web flow inside the GUI using `ASWebAuthenticationSession`.
enum GUIAuthFlow {

    /// Opens the Microsoft login page, waits for the redirect, and completes the token exchange.
    static func requestCode(
        oauthManager: OAuthManager,
        presentationAnchor: NSWindow?
    ) async throws -> OAuthToken {
        let pkce = PKCEPair.generate()

        // Build auth URL with PKCE challenge
        let azConfig = await extractConfig(from: oauthManager)
        var components = URLComponents(url: azConfig.authorizationURL, resolvingAgainstBaseURL: false)!
        var items = components.queryItems ?? []
        items += [
            URLQueryItem(name: "code_challenge", value: pkce.codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        components.queryItems = items
        let authURL = components.url!

        // Launch ASWebAuthenticationSession
        let callbackScheme = URL(string: azConfig.redirectURI)?.scheme ?? "msauth"
        let code = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: callbackScheme
            ) { callbackURL, error in
                if let error = error as? ASWebAuthenticationSessionError,
                   error.code == .canceledLogin {
                    cont.resume(throwing: AuthError.cancelled)
                    return
                }
                if let error = error {
                    cont.resume(throwing: error)
                    return
                }
                guard let callbackURL = callbackURL,
                      let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
                    cont.resume(throwing: AuthError.cancelled)
                    return
                }
                cont.resume(returning: code)
            }
            if let anchor = presentationAnchor {
                session.presentationContextProvider = WindowAnchorProvider(window: anchor)
            }
            session.prefersEphemeralWebBrowserSession = false
            session.start()
        }

        return try await oauthManager.handleAuthorizationCode(code, codeVerifier: pkce.codeVerifier)
    }

    // Extracts the AzureADConfig from the OAuthManager via a helper actor call
    private static func extractConfig(from manager: OAuthManager) async -> AzureADConfig {
        await manager.config
    }
}

// MARK: - Window anchor for ASWebAuthenticationSession

final class WindowAnchorProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    private weak var window: NSWindow?
    init(window: NSWindow) { self.window = window }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window ?? NSApp.windows.first!
    }
}
