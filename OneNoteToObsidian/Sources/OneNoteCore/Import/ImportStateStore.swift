import Foundation

// MARK: - Persistent import state (crash-resumable)

/// Persists per-page import status to `.onenote-import-state.json` in the vault root.
/// On a subsequent run, `NotebookImporter` uses this to skip already-completed pages
/// and retry failed/pending ones.
public actor ImportStateStore {

    private let stateFileURL: URL
    private var jobs: [String: JobRecord] = [:]   // keyed by page.id

    public init(vaultURL: URL) {
        self.stateFileURL = vaultURL.appendingPathComponent(".onenote-import-state.json")
    }

    // MARK: - Load / Save

    /// Loads state from disk (idempotent; returns empty state if file doesn't exist).
    public func load() {
        guard let data = try? Data(contentsOf: stateFileURL),
              let decoded = try? JSONDecoder().decode([String: JobRecord].self, from: data) else {
            return
        }
        jobs = decoded
    }

    /// Writes current state to disk atomically.
    public func flush() {
        guard let data = try? JSONEncoder().encode(jobs) else { return }
        try? data.write(to: stateFileURL, options: .atomic)
    }

    // MARK: - Job management

    public func markInProgress(_ page: Page) {
        jobs[page.id] = JobRecord(pageId: page.id, title: page.title, status: .inProgress,
                                  outputPath: nil, errorMessage: nil)
        flush()
    }

    public func markCompleted(_ page: Page, outputPath: String) {
        jobs[page.id] = JobRecord(pageId: page.id, title: page.title, status: .completed,
                                  outputPath: outputPath, errorMessage: nil)
        flush()
    }

    public func markFailed(_ page: Page, error: String) {
        jobs[page.id] = JobRecord(pageId: page.id, title: page.title, status: .failed,
                                  outputPath: nil, errorMessage: error)
        flush()
    }

    public func markSkipped(_ page: Page, reason: String) {
        jobs[page.id] = JobRecord(pageId: page.id, title: page.title, status: .skipped,
                                  outputPath: nil, errorMessage: reason)
        flush()
    }

    /// Returns true if the page should be skipped on this run.
    public func shouldSkip(_ page: Page, retryFailed: Bool) -> Bool {
        guard let job = jobs[page.id] else { return false }
        switch job.status {
        case .completed, .skipped: return true
        case .failed: return !retryFailed
        case .inProgress, .pending: return false
        }
    }

    // MARK: - Summary

    public func summary() -> (completed: Int, failed: Int, skipped: Int, pending: Int) {
        var c = 0, f = 0, s = 0, p = 0
        for job in jobs.values {
            switch job.status {
            case .completed: c += 1
            case .failed: f += 1
            case .skipped: s += 1
            case .pending, .inProgress: p += 1
            }
        }
        return (c, f, s, p)
    }

    /// Deletes the state file (use when starting a fresh import with `skipExisting = false`).
    public func reset() {
        jobs = [:]
        try? FileManager.default.removeItem(at: stateFileURL)
    }
}

// MARK: - Record model

public struct JobRecord: Codable, Sendable {
    public enum Status: String, Codable, Sendable {
        case pending, inProgress, completed, failed, skipped
    }
    public let pageId: String
    public let title: String
    public let status: Status
    public let outputPath: String?
    public let errorMessage: String?
}
