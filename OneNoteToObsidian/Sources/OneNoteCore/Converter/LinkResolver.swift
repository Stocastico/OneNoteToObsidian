import Foundation

/// Resolves OneNote internal links to Obsidian [[wikilinks]].
///
/// OneNote links look like:
///   https://onedrive.live.com/.../{pageID}?...
///   onenote:///.../{pageName}
///   onenote:https://...
///   https://www.onenote.com/.../{notebookID}/{sectionID}/{pageID}
public struct LinkResolver: Sendable {

    /// Maps OneNote page IDs to the page title (and therefore Markdown filename)
    public let titlesByPageID: [String: String]

    /// Maps page URLs (self links from the API) to page titles
    public let titlesByURL: [String: String]

    public init(titlesByPageID: [String: String] = [:], titlesByURL: [String: String] = [:]) {
        self.titlesByPageID = titlesByPageID
        self.titlesByURL = titlesByURL
    }

    // MARK: - Public API

    /// Returns an Obsidian wikilink if `href` is a recognisable OneNote page link,
    /// or nil if the link should be kept as-is.
    public func resolve(href: String) -> ResolvedLink {
        guard isOneNoteLink(href) else {
            return .external(href)
        }

        // Try matching by page ID
        if let pageID = extractPageID(from: href),
           let title = titlesByPageID[pageID] {
            return .wikilink(title)
        }

        // Try matching by self URL
        if let title = titlesByURL[href] {
            return .wikilink(title)
        }

        // It's an internal link but we couldn't resolve it
        return .unresolvedInternal(href)
    }

    // MARK: - Helpers

    public func isOneNoteLink(_ href: String) -> Bool {
        href.hasPrefix("onenote:") ||
        href.contains("onenote.com") ||
        href.contains("microsoft.com/en-us/microsoft-365/onenote")
    }

    /// Extracts the page ID from various OneNote URL formats.
    public func extractPageID(from href: String) -> String? {
        guard let url = URL(string: href) else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)

        // Query parameter forms: ?page-id=…  or  ?id=…
        let paramNames = ["page-id", "pageId", "id"]
        for name in paramNames {
            if let item = components?.queryItems?.first(where: { $0.name == name }),
               let value = item.value, !value.isEmpty {
                return value
            }
        }

        // Path-based: last UUID-shaped segment
        let pathComponents = url.pathComponents
        for segment in pathComponents.reversed() {
            if looksLikePageID(segment) { return segment }
        }
        return nil
    }

    private func looksLikePageID(_ s: String) -> Bool {
        // OneNote page IDs are typically long hex strings or GUIDs
        let uuidPattern = #"^[0-9a-fA-F\-]{20,}$"#
        return (try? NSRegularExpression(pattern: uuidPattern))
            .flatMap { $0.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) } != nil
    }
}

// MARK: - Result type

public enum ResolvedLink: Sendable, Equatable {
    case external(String)                 // Keep as-is
    case wikilink(String)                 // [[title]]
    case unresolvedInternal(String)       // Internal but unresolvable → strip
}

// MARK: - Builder

extension LinkResolver {
    /// Build a resolver from a list of page objects.
    public static func build(from pages: [Page]) -> LinkResolver {
        var byID: [String: String] = [:]
        var byURL: [String: String] = [:]
        for page in pages {
            let title = page.title.trimmingCharacters(in: .whitespacesAndNewlines)
            byID[page.id] = title
            if let selfURL = page.selfURL { byURL[selfURL] = title }
            if let contentURL = page.contentURL { byURL[contentURL] = title }
        }
        return LinkResolver(titlesByPageID: byID, titlesByURL: byURL)
    }
}
