import XCTest
@testable import OneNoteCore

/// Integration-style tests that convert a full fixture HTML file and compare
/// the output against a known-good expected Markdown file.
final class FixtureConverterTests: XCTestCase {

    private let converter = HTMLToMarkdownConverter()

    // MARK: - Helpers

    private func fixturesURL() throws -> URL {
        // Walk up from the compiled test bundle to find the Fixtures directory
        // Works both with `swift test` and Xcode.
        let bundle = Bundle(for: type(of: self))
        // When run via `swift test`, Bundle.module gives the test bundle resources
        // For our setup we use the source path directly
        let sourceRoot = URL(fileURLWithPath: #file)
            .deletingLastPathComponent()  // FixtureConverterTests.swift dir
            .appendingPathComponent("Fixtures")
        return sourceRoot
    }

    private func loadFixture(_ name: String) throws -> String {
        let url = try fixturesURL().appendingPathComponent(name)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func loadExpected(_ name: String) throws -> String {
        let url = try fixturesURL()
            .appendingPathComponent("expected_outputs")
            .appendingPathComponent(name)
        return try String(contentsOf: url, encoding: .utf8)
    }

    // MARK: - Tests

    func testSamplePageConversion() throws {
        let html = try loadFixture("sample_page.html")
        let expected = try loadExpected("sample_page.md")

        let actual = converter.convert(html)

        // Compare line by line for clear diffs on failure
        let actualLines = actual.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let expectedLines = expected.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }

        for (i, (a, e)) in zip(actualLines, expectedLines).enumerated() {
            XCTAssertEqual(a, e, "Line \(i + 1) mismatch")
        }
        XCTAssertEqual(actualLines.count, expectedLines.count, "Line count mismatch")
    }

    func testSamplePageContainsAllExpectedSections() throws {
        let html = try loadFixture("sample_page.html")
        let md = converter.convert(html)

        // Headings
        XCTAssertTrue(md.contains("# Project Overview"))
        XCTAssertTrue(md.contains("## Key Tasks"))
        XCTAssertTrue(md.contains("## To-Do Items"))
        XCTAssertTrue(md.contains("## Code Sample"))
        XCTAssertTrue(md.contains("## Data Table"))

        // Formatting
        XCTAssertTrue(md.contains("**bold statement**"))
        XCTAssertTrue(md.contains("*italic text*"))
        XCTAssertTrue(md.contains("~~strikethrough~~"))

        // Link
        XCTAssertTrue(md.contains("[Example Site](https://example.com)"))

        // List
        XCTAssertTrue(md.contains("- First item"))
        XCTAssertTrue(md.contains("  - Nested item A"))

        // Checkboxes
        XCTAssertTrue(md.contains("- [ ] Buy groceries"))
        XCTAssertTrue(md.contains("- [x] Send email to team"))

        // Code
        XCTAssertTrue(md.contains("```swift"))
        XCTAssertTrue(md.contains("print(\"Hello, World!\")"))

        // Table
        XCTAssertTrue(md.contains("| Name | Role | Status |"))
        XCTAssertTrue(md.contains("| Alice |"))

        // Image
        XCTAssertTrue(md.contains("![Architecture Diagram](https://example.com/diagram.png)"))

        // HR
        XCTAssertTrue(md.contains("---"))

        // Blockquote
        XCTAssertTrue(md.contains("> This is an important note to remember."))
    }

    func testInternalLinkStrippedWhenUnresolvable() throws {
        let html = try loadFixture("sample_page.html")
        let md = converter.convert(html) // no pageTitlesByID → internal link yields plain text
        // Should not contain a bare onenote: URL in the output
        XCTAssertFalse(md.contains("onenote.com/page?page-id"))
    }

    func testInternalLinkResolvedWhenPageMapProvided() throws {
        let html = try loadFixture("sample_page.html")
        var ctx = ConversionContext(
            pageTitle: "Project Overview",
            pageTitlesByID: ["ref-page-123": "Related Notes"]
        )
        let md = converter.convert(html, context: ctx)
        XCTAssertTrue(md.contains("[[Related Notes]]"), "Expected resolved wikilink, got: \(md)")
        _ = ctx
    }
}
