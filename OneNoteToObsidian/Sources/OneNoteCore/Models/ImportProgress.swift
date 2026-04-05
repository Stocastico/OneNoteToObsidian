import Foundation

// MARK: - Progress Tracking

public enum PageImportStatus: Sendable, Equatable {
    case pending
    case inProgress
    case succeeded
    case skipped(reason: String)
    case failed(error: String)
}

public struct PageImportResult: Sendable {
    public let page: Page
    public let status: PageImportStatus
    public let destinationURL: URL?
    public let duration: TimeInterval

    public init(page: Page, status: PageImportStatus, destinationURL: URL? = nil, duration: TimeInterval = 0) {
        self.page = page
        self.status = status
        self.destinationURL = destinationURL
        self.duration = duration
    }
}

public struct ImportProgress: Sendable {
    public var totalPages: Int
    public var completedPages: Int
    public var results: [PageImportResult]

    public var successCount: Int { results.filter { $0.status == .succeeded }.count }
    public var skippedCount: Int {
        results.filter {
            if case .skipped = $0.status { return true }
            return false
        }.count
    }
    public var failureCount: Int {
        results.filter {
            if case .failed = $0.status { return true }
            return false
        }.count
    }

    public var fractionCompleted: Double {
        guard totalPages > 0 else { return 0 }
        return Double(completedPages) / Double(totalPages)
    }

    public var isFinished: Bool { completedPages >= totalPages }

    public init(totalPages: Int = 0) {
        self.totalPages = totalPages
        self.completedPages = 0
        self.results = []
    }
}

// MARK: - Event stream

public enum ImportEvent: Sendable {
    case started(totalPages: Int)
    case pageStarted(page: Page, sectionPath: String)
    case pageCompleted(result: PageImportResult)
    case finished(progress: ImportProgress)
    case error(message: String)
}
