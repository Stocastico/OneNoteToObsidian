import Foundation
import SwiftUI
import OneNoteCore

// MARK: - App State

@MainActor
final class AppState: ObservableObject {

    // MARK: Auth
    @Published var isAuthenticated = false
    @Published var authError: String?

    // MARK: Notebooks
    @Published var notebooks: [NotebookTree] = []
    @Published var selectedNotebookIDs: Set<String> = []
    @Published var isLoadingNotebooks = false

    // MARK: Vault
    @Published var vaultURL: URL?

    // MARK: Import options
    @Published var downloadImages = true
    @Published var resolveInternalLinks = true
    @Published var addFrontmatter = true
    @Published var skipExisting = true
    @Published var importSubfolder = ""
    @Published var maxConcurrency = 4

    // MARK: Progress
    @Published var isImporting = false
    @Published var importProgress = ImportProgress()
    @Published var currentPageTitle = ""
    @Published var importFinished = false

    // MARK: Internal stack
    private(set) var oauthManager: OAuthManager?
    private(set) var graphClient: GraphAPIClient?

    // MARK: - Setup

    func setup(clientID: String) {
        let config = AzureADConfig(
            clientID: clientID,
            redirectURI: "msauth.com.onenote-to-obsidian://auth"
        )
        let storage = TokenStorage()
        let manager = OAuthManager(config: config, storage: storage)
        self.oauthManager = manager
        self.graphClient = GraphAPIClient(oauthManager: manager)

        Task {
            isAuthenticated = await manager.isAuthenticated()
        }
    }

    // MARK: - Authentication

    func signIn(presentationAnchor: NSWindow?) async {
        guard let manager = oauthManager else { return }
        authError = nil
        do {
            _ = try await GUIAuthFlow.requestCode(
                oauthManager: manager,
                presentationAnchor: presentationAnchor
            )
            isAuthenticated = await manager.isAuthenticated()
            if isAuthenticated { await loadNotebooks() }
        } catch {
            authError = error.localizedDescription
        }
    }

    func signOut() async {
        guard let manager = oauthManager else { return }
        try? await manager.signOut()
        isAuthenticated = false
        notebooks = []
        selectedNotebookIDs = []
        importFinished = false
    }

    // MARK: - Notebook loading

    func loadNotebooks() async {
        guard let client = graphClient else { return }
        isLoadingNotebooks = true
        defer { isLoadingNotebooks = false }
        do {
            let nbs = try await client.listNotebooks()
            var trees: [NotebookTree] = []
            for nb in nbs {
                let tree = try await client.notebookTree(notebook: nb)
                trees.append(tree)
            }
            notebooks = trees
        } catch {
            authError = error.localizedDescription
        }
    }

    // MARK: - Import

    func startImport() async {
        guard let client = graphClient, let manager = oauthManager, let vaultURL = vaultURL else { return }

        let selectedTrees = selectedNotebookIDs.isEmpty
            ? notebooks
            : notebooks.filter { selectedNotebookIDs.contains($0.notebook.id) }

        let importConfig = ImportConfig(
            vaultURL: vaultURL,
            downloadImages: downloadImages,
            resolveInternalLinks: resolveInternalLinks,
            addFrontmatter: addFrontmatter,
            importSubfolder: importSubfolder.isEmpty ? nil : importSubfolder,
            skipExisting: skipExisting,
            maxConcurrency: maxConcurrency
        )

        let importer = NotebookImporter(client: client, oauthManager: manager, config: importConfig)
        isImporting = true
        importFinished = false

        for await event in importer.importStream(trees: selectedTrees) {
            switch event {
            case .started(let total):
                importProgress = ImportProgress(totalPages: total)
            case .pageStarted(let page, _):
                currentPageTitle = page.title
            case .pageCompleted(let result):
                importProgress.results.append(result)
                importProgress.completedPages += 1
            case .finished(let progress):
                importProgress = progress
                isImporting = false
                importFinished = true
            case .error(let msg):
                authError = msg
                isImporting = false
            }
        }
    }
}
