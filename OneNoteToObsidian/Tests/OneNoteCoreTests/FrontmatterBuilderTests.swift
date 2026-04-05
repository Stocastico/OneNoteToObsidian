import XCTest
@testable import OneNoteCore

final class FrontmatterBuilderTests: XCTestCase {

    private let builder = FrontmatterBuilder()

    private func makePage(
        id: String = "page-1",
        title: String = "My Page",
        created: Date? = nil,
        modified: Date? = nil,
        selfURL: String? = nil
    ) -> Page {
        Page(id: id, title: title, createdDateTime: created, lastModifiedDateTime: modified,
             contentURL: nil, selfURL: selfURL, parentSection: nil)
    }

    // MARK: - Structure

    func testFrontmatterHasDelimiters() {
        let fm = builder.build(page: makePage(), notebookName: "Work", sectionPath: "Notes")
        XCTAssertTrue(fm.hasPrefix("---\n"))
        XCTAssertTrue(fm.contains("\n---\n"))
    }

    func testFrontmatterContainsTitle() {
        let fm = builder.build(page: makePage(title: "Hello World"), notebookName: "N", sectionPath: "S")
        XCTAssertTrue(fm.contains("title: \"Hello World\""))
    }

    func testFrontmatterContainsNotebook() {
        let fm = builder.build(page: makePage(), notebookName: "My Notebook", sectionPath: "S")
        XCTAssertTrue(fm.contains("notebook: \"My Notebook\""))
    }

    func testFrontmatterContainsSection() {
        let fm = builder.build(page: makePage(), notebookName: "N", sectionPath: "Group/Sub")
        XCTAssertTrue(fm.contains("section: \"Group/Sub\""))
    }

    func testFrontmatterContainsOnenoteID() {
        let fm = builder.build(page: makePage(id: "abc-123"), notebookName: "N", sectionPath: "S")
        XCTAssertTrue(fm.contains("onenote_id: \"abc-123\""))
    }

    func testFrontmatterWithSelfURL() {
        let fm = builder.build(page: makePage(selfURL: "https://onenote.com/page"), notebookName: "N", sectionPath: "S")
        XCTAssertTrue(fm.contains("onenote_url: \"https://onenote.com/page\""))
    }

    func testFrontmatterWithoutSelfURL() {
        let fm = builder.build(page: makePage(selfURL: nil), notebookName: "N", sectionPath: "S")
        XCTAssertFalse(fm.contains("onenote_url"))
    }

    func testFrontmatterEmptyTags() {
        let fm = builder.build(page: makePage(), notebookName: "N", sectionPath: "S")
        XCTAssertTrue(fm.contains("tags: []"))
    }

    func testFrontmatterWithTags() {
        let fm = builder.build(page: makePage(), notebookName: "N", sectionPath: "S", tags: ["work", "archive"])
        XCTAssertTrue(fm.contains("tags:"))
        XCTAssertTrue(fm.contains("  - \"work\""))
        XCTAssertTrue(fm.contains("  - \"archive\""))
    }

    func testFrontmatterWithDates() {
        let date = Date(timeIntervalSince1970: 1700000000) // known timestamp
        let fm = builder.build(page: makePage(created: date, modified: date), notebookName: "N", sectionPath: "S")
        XCTAssertTrue(fm.contains("created:"))
        XCTAssertTrue(fm.contains("modified:"))
    }

    // MARK: - YAML escaping

    func testYamlStringEscapesQuotes() {
        let result = builder.yamlString("He said \"hello\"")
        XCTAssertEqual(result, "\"He said \\\"hello\\\"\"")
    }

    func testYamlStringEscapesBackslash() {
        let result = builder.yamlString("path\\to\\file")
        XCTAssertEqual(result, "\"path\\\\to\\\\file\"")
    }

    func testFrontmatterTitleWithSpecialChars() {
        let fm = builder.build(page: makePage(title: "It's \"great\""), notebookName: "N", sectionPath: "S")
        // Quote escaped
        XCTAssertTrue(fm.contains("\\\"great\\\""))
    }
}
