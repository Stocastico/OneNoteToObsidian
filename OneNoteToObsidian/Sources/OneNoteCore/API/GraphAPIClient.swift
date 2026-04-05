import Foundation

// MARK: - Client

/// Thin wrapper around the Microsoft Graph API for OneNote resources.
public actor GraphAPIClient {

    private static let baseURL = "https://graph.microsoft.com/v1.0"
    private let session: URLSession
    private let oauthManager: OAuthManager

    public init(oauthManager: OAuthManager, session: URLSession = .shared) {
        self.oauthManager = oauthManager
        self.session = session
    }

    // MARK: - Notebooks

    public func listNotebooks() async throws -> [Notebook] {
        try await fetchAllPages(path: "/me/onenote/notebooks",
                                select: "id,displayName,createdDateTime,lastModifiedDateTime,self")
    }

    // MARK: - Section groups

    public func listSectionGroups(notebookID: String) async throws -> [SectionGroup] {
        try await fetchAllPages(path: "/me/onenote/notebooks/\(notebookID)/sectionGroups",
                                select: "id,displayName,createdDateTime,lastModifiedDateTime,parentNotebook,parentSectionGroup")
    }

    public func listChildSectionGroups(sectionGroupID: String) async throws -> [SectionGroup] {
        try await fetchAllPages(path: "/me/onenote/sectionGroups/\(sectionGroupID)/sectionGroups",
                                select: "id,displayName,createdDateTime,lastModifiedDateTime,parentNotebook,parentSectionGroup")
    }

    // MARK: - Sections

    public func listSections(notebookID: String) async throws -> [Section] {
        try await fetchAllPages(path: "/me/onenote/notebooks/\(notebookID)/sections",
                                select: "id,displayName,createdDateTime,lastModifiedDateTime,parentNotebook,parentSectionGroup")
    }

    public func listSections(sectionGroupID: String) async throws -> [Section] {
        try await fetchAllPages(path: "/me/onenote/sectionGroups/\(sectionGroupID)/sections",
                                select: "id,displayName,createdDateTime,lastModifiedDateTime,parentNotebook,parentSectionGroup")
    }

    // MARK: - Pages

    public func listPages(sectionID: String) async throws -> [Page] {
        try await fetchAllPages(path: "/me/onenote/sections/\(sectionID)/pages",
                                select: "id,title,createdDateTime,lastModifiedDateTime,contentUrl,self,parentSection")
    }

    // MARK: - Page content

    /// Returns the raw HTML content of a page.
    public func pageContent(page: Page) async throws -> String {
        let token = try await oauthManager.validAccessToken()
        let path: String
        if let urlString = page.contentURL {
            path = urlString
        } else {
            path = "\(Self.baseURL)/me/onenote/pages/\(page.id)/content"
        }
        guard let url = URL(string: path) else { throw ImportError.invalidURL(path) }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        try checkHTTPStatus(response, url: path)
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    /// Downloads a binary resource (image / attachment) and returns the raw bytes.
    public func resourceData(resourceURL: String) async throws -> (Data, HTTPURLResponse) {
        let token = try await oauthManager.validAccessToken()
        guard let url = URL(string: resourceURL) else { throw ImportError.invalidURL(resourceURL) }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        let http = response as! HTTPURLResponse
        try checkHTTPStatus(response, url: resourceURL)
        return (data, http)
    }

    // MARK: - Full hierarchy

    /// Fetches the complete notebook hierarchy for one notebook.
    public func notebookTree(notebook: Notebook) async throws -> NotebookTree {
        async let topSections = listSections(notebookID: notebook.id)
        async let topGroups = listSectionGroups(notebookID: notebook.id)

        let (sections, groups) = try await (topSections, topGroups)

        // Fetch pages for top-level sections concurrently
        let sectionNodes = try await withThrowingTaskGroup(of: SectionNode.self) { group in
            for section in sections {
                group.addTask {
                    let pages = try await self.listPages(sectionID: section.id)
                    return SectionNode(section: section, pages: pages)
                }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }

        // Recursively fetch section groups
        let groupNodes = try await withThrowingTaskGroup(of: SectionGroupNode.self) { group in
            for sg in groups {
                group.addTask {
                    try await self.fetchSectionGroupNode(sg)
                }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }

        return NotebookTree(
            notebook: notebook,
            sectionGroups: groupNodes,
            sections: sectionNodes.sorted { $0.section.displayName < $1.section.displayName }
        )
    }

    private func fetchSectionGroupNode(_ sg: SectionGroup) async throws -> SectionGroupNode {
        async let childSections = listSections(sectionGroupID: sg.id)
        async let childGroups = listChildSectionGroups(sectionGroupID: sg.id)

        let (sections, groups) = try await (childSections, childGroups)

        let sectionNodes = try await withThrowingTaskGroup(of: SectionNode.self) { group in
            for section in sections {
                group.addTask {
                    let pages = try await self.listPages(sectionID: section.id)
                    return SectionNode(section: section, pages: pages)
                }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }

        let childGroupNodes = try await withThrowingTaskGroup(of: SectionGroupNode.self) { group in
            for cg in groups {
                group.addTask { try await self.fetchSectionGroupNode(cg) }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }

        return SectionGroupNode(sectionGroup: sg, sections: sectionNodes, childGroups: childGroupNodes)
    }

    // MARK: - Generic paged fetcher

    private func fetchAllPages<T: Decodable>(path: String, select: String? = nil) async throws -> [T] {
        let token = try await oauthManager.validAccessToken()
        var results: [T] = []
        var urlString = "\(Self.baseURL)\(path)"
        if let select = select {
            urlString += "?$select=\(select)&$top=100"
        }

        while !urlString.isEmpty {
            guard let url = URL(string: urlString) else { throw ImportError.invalidURL(urlString) }

            var request = URLRequest(url: url)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            let (data, response) = try await session.data(for: request)
            try checkHTTPStatus(response, url: urlString)

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let page = try decoder.decode(GraphList<T>.self, from: data)
            results.append(contentsOf: page.value)
            urlString = page.nextLink ?? ""
        }
        return results
    }

    // MARK: - Status check

    private func checkHTTPStatus(_ response: URLResponse, url: String) throws {
        guard let http = response as? HTTPURLResponse else { return }
        switch http.statusCode {
        case 200..<300: return
        case 401: throw AuthError.notAuthenticated
        case 404: throw ImportError.notFound(url)
        case 429:
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 60
            throw ImportError.rateLimited(retryAfter)
        default:
            throw ImportError.httpError(http.statusCode, url)
        }
    }
}
