import Foundation

/// Writes Markdown notes to an Obsidian vault directory tree.
public actor VaultWriter {

    private let config: ImportConfig
    private let frontmatter: FrontmatterBuilder
    private let fileManager: FileManager

    public init(config: ImportConfig, fileManager: FileManager = .default) {
        self.config = config
        self.frontmatter = FrontmatterBuilder()
        self.fileManager = fileManager
    }

    // MARK: - Public API

    /// Write a single page to the vault.
    /// - Returns: The URL of the written file.
    public func writePage(
        page: Page,
        markdownBody: String,
        notebookName: String,
        sectionPath: [String]
    ) throws -> URL {
        let dirURL = directoryURL(notebookName: notebookName, sectionPath: sectionPath)
        try fileManager.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let filename = noteFilename(for: page)
        let fileURL = uniqueFileURL(base: dirURL.appendingPathComponent(filename))

        var content = ""
        if config.addFrontmatter {
            content += frontmatter.build(
                page: page,
                notebookName: notebookName,
                sectionPath: sectionPath.joined(separator: "/")
            )
        }
        content += markdownBody

        guard let data = content.data(using: .utf8) else {
            throw ImportError.vaultWriteError("UTF-8 encoding failed for \(page.title)")
        }
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    /// Checks whether a page was previously imported (by matching onenote_id in frontmatter).
    public func existingNote(for page: Page) -> URL? {
        let pattern = "onenote_id: \"\(page.id)\""
        guard let enumerator = fileManager.enumerator(
            at: config.notesRootURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "md",
                  let content = try? String(contentsOf: fileURL, encoding: .utf8),
                  content.contains(pattern) else { continue }
            return fileURL
        }
        return nil
    }

    // MARK: - Path helpers

    /// Returns the directory URL for the given notebook + section hierarchy.
    public func directoryURL(notebookName: String, sectionPath: [String]) -> URL {
        var url = config.notesRootURL.appendingPathComponent(sanitizePathComponent(notebookName))
        for component in sectionPath {
            url = url.appendingPathComponent(sanitizePathComponent(component))
        }
        return url
    }

    /// Computes the relative path from a note file back to the vault root
    /// (used for attachment links in the converted Markdown).
    public func relativePathToRoot(from noteURL: URL) -> String {
        let noteDir = noteURL.deletingLastPathComponent()
        var rootURL = config.vaultURL
        // Normalise
        rootURL = rootURL.standardized
        let normalized = noteDir.standardized

        var common = rootURL.pathComponents
        var target = normalized.pathComponents

        while !common.isEmpty && !target.isEmpty && common[0] == target[0] {
            common.removeFirst()
            target.removeFirst()
        }

        let upCount = common.count
        let ups = Array(repeating: "..", count: upCount)
        let downs = target
        let components = ups + downs
        if components.isEmpty { return "./" }
        return components.joined(separator: "/") + "/"
    }

    // MARK: - Filename generation

    private func noteFilename(for page: Page) -> String {
        let base = sanitizePathComponent(page.title.isEmpty ? "Untitled" : page.title)
        return truncateFilename(base, maxBytes: 200) + ".md"
    }

    private func uniqueFileURL(base: URL) -> URL {
        guard fileManager.fileExists(atPath: base.path) else { return base }
        let dir = base.deletingLastPathComponent()
        let ext = base.pathExtension
        let name = base.deletingPathExtension().lastPathComponent
        var counter = 2
        while true {
            let candidate = dir.appendingPathComponent("\(name) \(counter).\(ext)")
            if !fileManager.fileExists(atPath: candidate.path) { return candidate }
            counter += 1
        }
    }
}

// MARK: - Path component sanitisation

public func sanitizePathComponent(_ name: String) -> String {
    // Remove characters not allowed in macOS directory/file names
    let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|\0")
    let sanitized = name.unicodeScalars
        .map { invalid.contains($0) ? "_" : Character($0) }
        .map(String.init)
        .joined()
    let trimmed = sanitized.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    return trimmed.isEmpty ? "Untitled" : trimmed
}
