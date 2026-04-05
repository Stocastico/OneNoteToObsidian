import XCTest
@testable import OneNoteCore

final class ImportStateStoreTests: XCTestCase {

    private var tempVaultURL: URL!

    override func setUp() async throws {
        tempVaultURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempVaultURL, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: tempVaultURL)
    }

    private func makePage(id: String, title: String) -> Page {
        Page(id: id, title: title, createdDateTime: nil, lastModifiedDateTime: nil,
             contentURL: nil, selfURL: nil, parentSection: nil)
    }

    // MARK: - Tests

    func testFreshStoreSkipsNothing() async {
        let store = ImportStateStore(vaultURL: tempVaultURL)
        await store.load()
        let page = makePage(id: "p1", title: "Page 1")
        let shouldSkip = await store.shouldSkip(page, retryFailed: false)
        XCTAssertFalse(shouldSkip)
    }

    func testCompletedPageIsSkipped() async {
        let store = ImportStateStore(vaultURL: tempVaultURL)
        let page = makePage(id: "p1", title: "Page 1")
        await store.markCompleted(page, outputPath: "Notebook/Section/Page 1.md")
        let shouldSkip = await store.shouldSkip(page, retryFailed: false)
        XCTAssertTrue(shouldSkip)
    }

    func testFailedPageIsNotSkippedWhenRetryEnabled() async {
        let store = ImportStateStore(vaultURL: tempVaultURL)
        let page = makePage(id: "p1", title: "Page 1")
        await store.markFailed(page, error: "Network error")
        let shouldSkip = await store.shouldSkip(page, retryFailed: true)
        XCTAssertFalse(shouldSkip)
    }

    func testFailedPageIsSkippedWhenRetryDisabled() async {
        let store = ImportStateStore(vaultURL: tempVaultURL)
        let page = makePage(id: "p1", title: "Page 1")
        await store.markFailed(page, error: "Network error")
        let shouldSkip = await store.shouldSkip(page, retryFailed: false)
        XCTAssertTrue(shouldSkip)
    }

    func testRoundTripPersistence() async {
        let page = makePage(id: "p2", title: "Page 2")

        // Write in one store instance
        let store1 = ImportStateStore(vaultURL: tempVaultURL)
        await store1.markCompleted(page, outputPath: "Notebook/Page 2.md")

        // Read in a fresh instance
        let store2 = ImportStateStore(vaultURL: tempVaultURL)
        await store2.load()
        let shouldSkip = await store2.shouldSkip(page, retryFailed: false)
        XCTAssertTrue(shouldSkip, "Completed status should survive a reload")
    }

    func testCorruptedFileReturnsEmptyState() async {
        // Write garbage to the state file
        let stateURL = tempVaultURL.appendingPathComponent(".onenote-import-state.json")
        try? "not valid json {{{".data(using: .utf8)?.write(to: stateURL)

        let store = ImportStateStore(vaultURL: tempVaultURL)
        await store.load()     // should not crash

        let page = makePage(id: "any", title: "Any")
        let shouldSkip = await store.shouldSkip(page, retryFailed: false)
        XCTAssertFalse(shouldSkip, "Corrupted state should be treated as empty")
    }

    func testSummaryCountsCorrectly() async {
        let store = ImportStateStore(vaultURL: tempVaultURL)
        await store.markCompleted(makePage(id: "c1", title: "C1"), outputPath: "c1.md")
        await store.markCompleted(makePage(id: "c2", title: "C2"), outputPath: "c2.md")
        await store.markFailed(makePage(id: "f1", title: "F1"), error: "err")
        await store.markSkipped(makePage(id: "s1", title: "S1"), reason: "exists")

        let summary = await store.summary()
        XCTAssertEqual(summary.completed, 2)
        XCTAssertEqual(summary.failed, 1)
        XCTAssertEqual(summary.skipped, 1)
        XCTAssertEqual(summary.pending, 0)
    }

    func testResetClearsState() async {
        let store = ImportStateStore(vaultURL: tempVaultURL)
        let page = makePage(id: "p1", title: "Page 1")
        await store.markCompleted(page, outputPath: "p1.md")
        await store.reset()

        let shouldSkip = await store.shouldSkip(page, retryFailed: false)
        XCTAssertFalse(shouldSkip, "After reset, page should not be skipped")

        // State file should be gone
        let stateURL = tempVaultURL.appendingPathComponent(".onenote-import-state.json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: stateURL.path))
    }
}
