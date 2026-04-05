import Foundation

// MARK: - Importer

/// Orchestrates the full OneNote → Obsidian import pipeline.
public final class NotebookImporter: @unchecked Sendable {

    private let client: GraphAPIClient
    private let oauthManager: OAuthManager
    private let config: ImportConfig
    private let writer: VaultWriter
    private let converter: HTMLToMarkdownConverter
    private let imageHandler: ImageHandler
    private var eventContinuation: AsyncStream<ImportEvent>.Continuation?

    // Lazy-built link resolver (populated once we have all pages)
    private var linkResolver: LinkResolver = LinkResolver()

    public init(client: GraphAPIClient, oauthManager: OAuthManager, config: ImportConfig) {
        self.client = client
        self.oauthManager = oauthManager
        self.config = config
        self.writer = VaultWriter(config: config)
        self.converter = HTMLToMarkdownConverter()
        self.imageHandler = ImageHandler(attachmentsURL: config.attachmentsURL)
    }

    // MARK: - Public API

    /// Returns an `AsyncStream` of `ImportEvent` values.
    /// Starts the import immediately in a background task.
    public func importStream(trees: [NotebookTree]) -> AsyncStream<ImportEvent> {
        let stream = AsyncStream<ImportEvent> { continuation in
            self.eventContinuation = continuation
            Task {
                await self.run(trees: trees)
                continuation.finish()
            }
        }
        return stream
    }

    /// Synchronous-ish wrapper for CLI usage – collects all pages, runs import, returns final progress.
    public func runImport(trees: [NotebookTree]) async throws -> ImportProgress {
        var progress = ImportProgress()

        // Collect all pages for link resolver
        var allPages: [Page] = []
        for tree in trees {
            allPages += collectAllPages(tree: tree)
        }
        linkResolver = LinkResolver.build(from: allPages)
        progress.totalPages = allPages.count

        emit(.started(totalPages: allPages.count))

        // Process each tree
        for tree in trees {
            try await importTree(tree, progress: &progress)
        }

        emit(.finished(progress: progress))
        return progress
    }

    // MARK: - Private

    private func run(trees: [NotebookTree]) async {
        do {
            _ = try await runImport(trees: trees)
        } catch {
            emit(.error(message: error.localizedDescription))
        }
    }

    private func emit(_ event: ImportEvent) {
        eventContinuation?.yield(event)
    }

    // MARK: - Tree traversal

    private func importTree(_ tree: NotebookTree, progress: inout ImportProgress) async throws {
        let notebookName = tree.notebook.displayName

        // Top-level sections
        for sectionNode in tree.sections {
            try await importSectionNode(sectionNode, notebookName: notebookName, sectionPath: [], progress: &progress)
        }
        // Section groups
        for groupNode in tree.sectionGroups {
            try await importGroupNode(groupNode, notebookName: notebookName, groupPath: [], progress: &progress)
        }
    }

    private func importGroupNode(_ node: SectionGroupNode, notebookName: String, groupPath: [String], progress: inout ImportProgress) async throws {
        let newPath = groupPath + [node.sectionGroup.displayName]
        for sectionNode in node.sections {
            try await importSectionNode(sectionNode, notebookName: notebookName, sectionPath: newPath, progress: &progress)
        }
        for childGroup in node.childGroups {
            try await importGroupNode(childGroup, notebookName: notebookName, groupPath: newPath, progress: &progress)
        }
    }

    private func importSectionNode(_ node: SectionNode, notebookName: String, sectionPath: [String], progress: inout ImportProgress) async throws {
        let fullPath = sectionPath + [node.section.displayName]
        for page in node.pages {
            try await importPage(page, notebookName: notebookName, sectionPath: fullPath, progress: &progress)
        }
    }

    // MARK: - Single page import

    private func importPage(_ page: Page, notebookName: String, sectionPath: [String], progress: inout ImportProgress) async throws {
        let sectionPathString = sectionPath.joined(separator: "/")
        emit(.pageStarted(page: page, sectionPath: sectionPathString))
        let start = Date()

        do {
            // Skip existing?
            if config.skipExisting {
                if let existing = await writer.existingNote(for: page) {
                    let result = PageImportResult(page: page, status: .skipped(reason: "already imported"), destinationURL: existing, duration: 0)
                    progress.results.append(result)
                    progress.completedPages += 1
                    emit(.pageCompleted(result: result))
                    return
                }
            }

            // Fetch HTML
            let html = try await client.pageContent(page: page)

            // Download images
            var resourceMap: [String: String] = [:]
            if config.downloadImages {
                let token = try await oauthManager.validAccessToken()
                resourceMap = try await downloadImages(from: html, accessToken: token)
            }

            // Build conversion context
            let noteDir = await writer.directoryURL(notebookName: notebookName, sectionPath: sectionPath)
            let noteURL = noteDir.appendingPathComponent(page.title + ".md")
            let pathToRoot = await writer.relativePathToRoot(from: noteURL)

            var ctx = ConversionContext(
                pageTitle: page.title,
                pageTitlesByID: linkResolver.titlesByPageID,
                resourceURLToLocalPath: resourceMap,
                pathToVaultRoot: pathToRoot
            )

            // Convert HTML → Markdown
            let markdown = converter.convert(html, context: ctx)
            _ = ctx

            // Write to vault
            let destURL = try await writer.writePage(
                page: page,
                markdownBody: markdown,
                notebookName: notebookName,
                sectionPath: sectionPath
            )

            let result = PageImportResult(
                page: page,
                status: .succeeded,
                destinationURL: destURL,
                duration: Date().timeIntervalSince(start)
            )
            progress.results.append(result)
            progress.completedPages += 1
            emit(.pageCompleted(result: result))

        } catch {
            let result = PageImportResult(
                page: page,
                status: .failed(error: error.localizedDescription),
                duration: Date().timeIntervalSince(start)
            )
            progress.results.append(result)
            progress.completedPages += 1
            emit(.pageCompleted(result: result))
        }
    }

    // MARK: - Image extraction and download

    private func downloadImages(from html: String, accessToken: String) async throws -> [String: String] {
        let srcs = extractImageSources(from: html)
        var map: [String: String] = [:]

        // Download concurrently up to config.maxConcurrency
        let token = accessToken
        try await withThrowingTaskGroup(of: (String, String)?.self) { group in
            var inFlight = 0
            var srcIterator = srcs.makeIterator()

            func submit() {
                guard let src = srcIterator.next() else { return }
                let name = URL(string: src)?.lastPathComponent
                group.addTask {
                    let path = try await self.imageHandler.download(
                        resourceURL: src,
                        suggestedName: name,
                        accessToken: token
                    )
                    return (src, path)
                }
                inFlight += 1
            }

            for _ in 0..<min(config.maxConcurrency, srcs.count) { submit() }

            for try await result in group {
                if let (src, path) = result {
                    map[src] = path
                }
                inFlight -= 1
                submit()
            }
        }
        return map
    }

    private func extractImageSources(from html: String) -> [String] {
        // Quick regex to find src attributes in img tags
        var sources: [String] = []
        let pattern = #"<img[^>]+src=\"([^\"]+)\""#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        let matches = regex.matches(in: html, range: NSRange(html.startIndex..., in: html))
        for match in matches {
            if let range = Range(match.range(at: 1), in: html) {
                sources.append(String(html[range]))
            }
        }
        return sources
    }

    // MARK: - Helpers

    private func collectAllPages(tree: NotebookTree) -> [Page] {
        var pages: [Page] = []
        for s in tree.sections { pages += s.pages }
        for g in tree.sectionGroups { pages += collectPagesFromGroup(g) }
        return pages
    }

    private func collectPagesFromGroup(_ node: SectionGroupNode) -> [Page] {
        var pages: [Page] = []
        for s in node.sections { pages += s.pages }
        for g in node.childGroups { pages += collectPagesFromGroup(g) }
        return pages
    }
}

