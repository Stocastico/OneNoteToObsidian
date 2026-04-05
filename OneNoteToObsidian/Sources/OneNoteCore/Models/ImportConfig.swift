import Foundation

/// Configuration for an import run
public struct ImportConfig: Sendable {
    /// Path to the root of the Obsidian vault
    public var vaultURL: URL

    /// IDs of notebooks to import (nil = all notebooks)
    public var notebookIDs: Set<String>?

    /// Whether to download and embed images locally
    public var downloadImages: Bool

    /// Whether to rewrite internal OneNote links to Obsidian [[wikilinks]]
    public var resolveInternalLinks: Bool

    /// Whether to add YAML frontmatter to each note
    public var addFrontmatter: Bool

    /// Subfolder within the vault root to place imported notes (nil = vault root)
    public var importSubfolder: String?

    /// Name of the folder to store downloaded attachments
    public var attachmentsFolderName: String

    /// Whether to skip pages that were already imported (detected by onenote_id frontmatter)
    public var skipExisting: Bool

    /// Max concurrent page downloads
    public var maxConcurrency: Int

    public init(
        vaultURL: URL,
        notebookIDs: Set<String>? = nil,
        downloadImages: Bool = true,
        resolveInternalLinks: Bool = true,
        addFrontmatter: Bool = true,
        importSubfolder: String? = nil,
        attachmentsFolderName: String = "_attachments",
        skipExisting: Bool = true,
        maxConcurrency: Int = 4
    ) {
        self.vaultURL = vaultURL
        self.notebookIDs = notebookIDs
        self.downloadImages = downloadImages
        self.resolveInternalLinks = resolveInternalLinks
        self.addFrontmatter = addFrontmatter
        self.importSubfolder = importSubfolder
        self.attachmentsFolderName = attachmentsFolderName
        self.skipExisting = skipExisting
        self.maxConcurrency = maxConcurrency
    }

    /// Resolved root URL where notes are written
    public var notesRootURL: URL {
        if let sub = importSubfolder, !sub.isEmpty {
            return vaultURL.appendingPathComponent(sub)
        }
        return vaultURL
    }

    /// Resolved URL for the attachments folder
    public var attachmentsURL: URL {
        vaultURL.appendingPathComponent(attachmentsFolderName)
    }
}
