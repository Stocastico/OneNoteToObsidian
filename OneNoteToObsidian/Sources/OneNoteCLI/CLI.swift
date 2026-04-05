import ArgumentParser
import Foundation
import OneNoteCore

// MARK: - Root command

@main
struct OneNoteCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "onenote-to-obsidian",
        abstract: "Import OneNote notebooks into an Obsidian vault.",
        version: "1.0.0",
        subcommands: [AuthCommand.self, ListCommand.self, ImportCommand.self, SignOutCommand.self]
    )
}

// MARK: - Shared options

struct GlobalOptions: ParsableArguments {
    @Option(name: .long, help: "Azure AD application (client) ID.")
    var clientID: String = ProcessInfo.processInfo.environment["ONENOTE_CLIENT_ID"] ?? ""
}

// MARK: - auth

struct AuthCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "auth",
        abstract: "Authenticate with your Microsoft account."
    )

    @OptionGroup var global: GlobalOptions

    func run() async throws {
        let clientID = requireClientID(global.clientID)
        let config = AzureADConfig(
            clientID: clientID,
            redirectURI: "http://localhost:8765/auth"
        )
        let storage = TokenStorage()
        let manager = OAuthManager(config: config, storage: storage)

        print("Starting local auth server on http://localhost:8765/auth …")
        let code = try await LocalAuthServer.waitForCode(config: config)
        let pkce = PKCEPair.generate()

        _ = try await manager.handleAuthorizationCode(code, codeVerifier: pkce.codeVerifier)
        print("✓ Authentication successful. Token saved to Keychain.")
    }
}

// MARK: - sign-out

struct SignOutCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sign-out",
        abstract: "Remove saved credentials."
    )

    func run() async throws {
        let storage = TokenStorage()
        let manager = OAuthManager(config: AzureADConfig(clientID: ""), storage: storage)
        try await manager.signOut()
        print("✓ Signed out.")
    }
}

// MARK: - list-notebooks

struct ListCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list-notebooks",
        abstract: "List available OneNote notebooks."
    )

    @OptionGroup var global: GlobalOptions

    func run() async throws {
        let clientID = requireClientID(global.clientID)
        let (manager, client) = makeStack(clientID: clientID)
        _ = manager

        let notebooks = try await client.listNotebooks()
        if notebooks.isEmpty {
            print("No notebooks found.")
            return
        }
        print("\nAvailable notebooks:")
        for nb in notebooks {
            print("  • \(nb.displayName)  [\(nb.id)]")
        }
    }
}

// MARK: - import

struct ImportCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "import",
        abstract: "Import OneNote notebooks into an Obsidian vault."
    )

    @OptionGroup var global: GlobalOptions

    @Option(name: .shortAndLong, help: "Path to the Obsidian vault root directory.")
    var vault: String

    @Option(name: .shortAndLong, help: "Comma-separated notebook names to import (default: all).")
    var notebooks: String?

    @Option(name: .long, help: "Subfolder inside the vault to place imported notes.")
    var subfolder: String?

    @Flag(name: .long, help: "Skip pages that were already imported.")
    var skipExisting: Bool = true

    @Flag(name: .long, inversion: .prefixedWithNo, help: "Download images locally (default: true).")
    var downloadImages: Bool = true

    @Flag(name: .long, inversion: .prefixedWithNo, help: "Rewrite OneNote internal links to [[wikilinks]] (default: true).")
    var resolveLinks: Bool = true

    @Flag(name: .long, inversion: .prefixedWithNo, help: "Add YAML frontmatter (default: true).")
    var frontmatter: Bool = true

    @Option(name: .long, help: "Max concurrent page downloads.", transform: { Int($0) ?? 4 })
    var concurrency: Int = 4

    func run() async throws {
        let clientID = requireClientID(global.clientID)
        let vaultURL = URL(fileURLWithPath: (vault as NSString).expandingTildeInPath)
        let (manager, client) = makeStack(clientID: clientID)

        // Build import config
        let importConfig = ImportConfig(
            vaultURL: vaultURL,
            downloadImages: downloadImages,
            resolveInternalLinks: resolveLinks,
            addFrontmatter: frontmatter,
            importSubfolder: subfolder,
            skipExisting: skipExisting,
            maxConcurrency: concurrency
        )

        // Fetch all notebooks, then filter by name if requested
        print("Fetching notebooks …")
        var allNotebooks = try await client.listNotebooks()
        if let filter = notebooks {
            let names = Set(filter.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
            allNotebooks = allNotebooks.filter { names.contains($0.displayName) }
            if allNotebooks.isEmpty {
                print("No matching notebooks found for: \(filter)")
                return
            }
        }

        // Fetch full hierarchy for each notebook
        print("Fetching notebook hierarchy …")
        var trees: [NotebookTree] = []
        for nb in allNotebooks {
            print("  → \(nb.displayName)")
            let tree = try await client.notebookTree(notebook: nb)
            trees.append(tree)
        }

        // Run import
        let importer = NotebookImporter(client: client, oauthManager: manager, config: importConfig)
        let progress = try await importer.runImport(trees: trees)

        // Print results
        printSummary(progress)
    }

    private func printSummary(_ progress: ImportProgress) {
        print("\n──────────────────────────────")
        print("Import complete")
        print("  ✓ Succeeded : \(progress.successCount)")
        print("  ↷ Skipped   : \(progress.skippedCount)")
        print("  ✗ Failed    : \(progress.failureCount)")
        print("──────────────────────────────")

        if progress.failureCount > 0 {
            print("\nFailed pages:")
            for result in progress.results {
                if case .failed(let err) = result.status {
                    print("  • \(result.page.title): \(err)")
                }
            }
        }
    }
}

// MARK: - Helpers

private func requireClientID(_ id: String) -> String {
    if id.isEmpty {
        fputs("Error: Azure AD client ID required. Set --client-id or ONENOTE_CLIENT_ID env var.\n", stderr)
        Foundation.exit(1)
    }
    return id
}

private func makeStack(clientID: String) -> (OAuthManager, GraphAPIClient) {
    let azConfig = AzureADConfig(clientID: clientID, redirectURI: "http://localhost:8765/auth")
    let storage = TokenStorage()
    let manager = OAuthManager(config: azConfig, storage: storage)
    let client = GraphAPIClient(oauthManager: manager)
    return (manager, client)
}

// MARK: - Local HTTP server for OAuth redirect

enum LocalAuthServer {
    /// Launches the system browser for the OAuth flow, starts a local HTTP server,
    /// and returns the authorization code once the redirect arrives.
    static func waitForCode(config: AzureADConfig) async throws -> String {
        let pkce = PKCEPair.generate()

        var components = URLComponents(url: config.authorizationURL, resolvingAgainstBaseURL: false)!
        var items = components.queryItems ?? []
        items += [
            URLQueryItem(name: "code_challenge", value: pkce.codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]
        components.queryItems = items
        let authURL = components.url!

        // Open browser
        let openProcess = Process()
        openProcess.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        openProcess.arguments = [authURL.absoluteString]
        try openProcess.run()
        openProcess.waitUntilExit()

        // Start a minimal HTTP listener on port 8765
        return try await withCheckedThrowingContinuation { continuation in
            Task.detached {
                do {
                    let code = try await Self.listenForCode(port: 8765)
                    continuation.resume(returning: code)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func listenForCode(port: UInt16) async throws -> String {
        // Use POSIX sockets directly (no Network framework dependency)
        let serverFD = socket(AF_INET, SOCK_STREAM, 0)
        guard serverFD >= 0 else { throw ImportError.vaultWriteError("Cannot create socket") }
        defer { close(serverFD) }

        var reuseAddr: Int32 = 1
        setsockopt(serverFD, SOL_SOCKET, SO_REUSEADDR, &reuseAddr, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = 0 // INADDR_ANY

        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(serverFD, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { throw ImportError.vaultWriteError("Cannot bind port \(port)") }
        listen(serverFD, 1)

        let clientFD = accept(serverFD, nil, nil)
        guard clientFD >= 0 else { throw ImportError.vaultWriteError("Accept failed") }
        defer { close(clientFD) }

        var buffer = [UInt8](repeating: 0, count: 4096)
        let bytesRead = recv(clientFD, &buffer, buffer.count - 1, 0)
        guard bytesRead > 0 else { throw ImportError.vaultWriteError("Empty request") }

        let request = String(bytes: buffer.prefix(bytesRead), encoding: .utf8) ?? ""
        // Send a simple HTML response
        let html = "<html><body><h2>Authentication successful!</h2><p>You can close this tab.</p></body></html>"
        let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n\(html)"
        if let responseData = response.data(using: .utf8) {
            responseData.withUnsafeBytes { ptr in
                _ = send(clientFD, ptr.baseAddress, ptr.count, 0)
            }
        }

        // Extract code from GET /auth?code=...
        let pattern = #"code=([^&\s\r\n]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: request, range: NSRange(request.startIndex..., in: request)),
              let range = Range(match.range(at: 1), in: request) else {
            throw AuthError.cancelled
        }
        return String(request[range])
    }
}
