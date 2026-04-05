import Foundation

// MARK: - Graph API Response Wrappers

public struct GraphList<T: Codable>: Codable {
    public let value: [T]
    public let nextLink: String?

    enum CodingKeys: String, CodingKey {
        case value
        case nextLink = "@odata.nextLink"
    }
}

// MARK: - OneNote Objects

public struct Notebook: Codable, Identifiable, Sendable {
    public let id: String
    public let displayName: String
    public let createdDateTime: Date?
    public let lastModifiedDateTime: Date?
    public let selfURL: String?

    enum CodingKeys: String, CodingKey {
        case id, displayName, createdDateTime, lastModifiedDateTime
        case selfURL = "self"
    }
}

public struct SectionGroup: Codable, Identifiable, Sendable {
    public let id: String
    public let displayName: String
    public let createdDateTime: Date?
    public let lastModifiedDateTime: Date?
    public let parentNotebook: ParentRef?
    public let parentSectionGroup: ParentRef?
    // Populated after fetching children
    public var sections: [Section]?
    public var sectionGroups: [SectionGroup]?
}

public struct Section: Codable, Identifiable, Sendable {
    public let id: String
    public let displayName: String
    public let createdDateTime: Date?
    public let lastModifiedDateTime: Date?
    public let parentNotebook: ParentRef?
    public let parentSectionGroup: ParentRef?
}

public struct Page: Codable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let createdDateTime: Date?
    public let lastModifiedDateTime: Date?
    public let contentURL: String?
    public let selfURL: String?
    public let parentSection: ParentRef?

    enum CodingKeys: String, CodingKey {
        case id, title, createdDateTime, lastModifiedDateTime
        case contentURL = "contentUrl"
        case selfURL = "self"
        case parentSection
    }
}

public struct ParentRef: Codable, Sendable {
    public let id: String?
    public let displayName: String?
    public let selfURL: String?

    enum CodingKeys: String, CodingKey {
        case id, displayName
        case selfURL = "self"
    }
}

// MARK: - Hierarchical Notebook Tree

/// Full notebook hierarchy ready for import selection
public struct NotebookTree: Sendable {
    public let notebook: Notebook
    public var sectionGroups: [SectionGroupNode]
    public var sections: [SectionNode]

    public init(notebook: Notebook, sectionGroups: [SectionGroupNode] = [], sections: [SectionNode] = []) {
        self.notebook = notebook
        self.sectionGroups = sectionGroups
        self.sections = sections
    }
}

public struct SectionGroupNode: Sendable {
    public let sectionGroup: SectionGroup
    public var sections: [SectionNode]
    public var childGroups: [SectionGroupNode]

    public init(sectionGroup: SectionGroup, sections: [SectionNode] = [], childGroups: [SectionGroupNode] = []) {
        self.sectionGroup = sectionGroup
        self.sections = sections
        self.childGroups = childGroups
    }
}

public struct SectionNode: Sendable {
    public let section: Section
    public var pages: [Page]

    public init(section: Section, pages: [Page] = []) {
        self.section = section
        self.pages = pages
    }
}
