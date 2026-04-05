import Foundation

/// Builds YAML frontmatter for an Obsidian note.
public struct FrontmatterBuilder: Sendable {

    private static let dateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public init() {}

    /// Generates a YAML frontmatter block for the given page.
    /// - Parameters:
    ///   - page: The OneNote page
    ///   - notebookName: Parent notebook display name
    ///   - sectionPath: `/`-separated path through section groups and sections
    ///   - tags: Extra Obsidian tags to add
    /// - Returns: String including the `---` delimiters and a trailing newline
    public func build(
        page: Page,
        notebookName: String,
        sectionPath: String,
        tags: [String] = []
    ) -> String {
        var lines = ["---"]

        lines.append("title: \(yamlString(page.title))")

        if let created = page.createdDateTime {
            lines.append("created: \(Self.dateFormatter.string(from: created))")
        }
        if let modified = page.lastModifiedDateTime {
            lines.append("modified: \(Self.dateFormatter.string(from: modified))")
        }

        lines.append("notebook: \(yamlString(notebookName))")
        lines.append("section: \(yamlString(sectionPath))")

        if !tags.isEmpty {
            lines.append("tags:")
            for tag in tags { lines.append("  - \(yamlString(tag))") }
        } else {
            lines.append("tags: []")
        }

        lines.append("onenote_id: \(yamlString(page.id))")

        if let url = page.selfURL {
            lines.append("onenote_url: \(yamlString(url))")
        }

        lines.append("---")
        lines.append("")
        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    /// Wraps a string in YAML double quotes, escaping internal quotes.
    public func yamlString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
