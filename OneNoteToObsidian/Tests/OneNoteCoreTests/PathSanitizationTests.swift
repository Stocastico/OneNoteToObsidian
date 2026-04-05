import XCTest
@testable import OneNoteCore

final class PathSanitizationTests: XCTestCase {

    // MARK: - sanitizeFilename

    func testNormalFilenameUnchanged() {
        XCTAssertEqual(sanitizeFilename("MyNote"), "MyNote")
    }

    func testSlashReplaced() {
        XCTAssertEqual(sanitizeFilename("path/to/file"), "path_to_file")
    }

    func testColonReplaced() {
        XCTAssertEqual(sanitizeFilename("C:Windows"), "C_Windows")
    }

    func testQuestionMarkReplaced() {
        XCTAssertEqual(sanitizeFilename("what?ever"), "what_ever")
    }

    func testBackslashReplaced() {
        XCTAssertEqual(sanitizeFilename("path\\file"), "path_file")
    }

    func testLeadingDotTrimmed() {
        XCTAssertEqual(sanitizeFilename(".hiddenfile"), "hiddenfile")
    }

    func testTrailingSpaceTrimmed() {
        XCTAssertEqual(sanitizeFilename("note   "), "note")
    }

    func testEmptyStringReturnsUntitled() {
        XCTAssertEqual(sanitizeFilename(""), "untitled")
    }

    func testAllInvalidCharactersReturnsUntitled() {
        XCTAssertEqual(sanitizeFilename("///"), "untitled")
    }

    func testUnicodePreserved() {
        XCTAssertEqual(sanitizeFilename("Ñoño"), "Ñoño")
    }

    func testEmojiPreserved() {
        XCTAssertEqual(sanitizeFilename("Meeting 🎉"), "Meeting 🎉")
    }

    // MARK: - sanitizePathComponent

    func testPathComponentNormal() {
        XCTAssertEqual(sanitizePathComponent("Work Notebook"), "Work Notebook")
    }

    func testPathComponentSlash() {
        XCTAssertEqual(sanitizePathComponent("Notes/2024"), "Notes_2024")
    }

    func testPathComponentAllInvalid() {
        XCTAssertEqual(sanitizePathComponent("..."), "Untitled")
    }

    // MARK: - truncateFilename

    func testShortFilenameUnchanged() {
        XCTAssertEqual(truncateFilename("short"), "short")
    }

    func testLongFilenameIsTruncated() {
        let long = String(repeating: "a", count: 300)
        let result = truncateFilename(long, maxBytes: 200)
        XCTAssertLessThanOrEqual(result.utf8.count, 200)
    }

    func testExactLengthFilenameUnchanged() {
        let exact = String(repeating: "b", count: 200)
        XCTAssertEqual(truncateFilename(exact, maxBytes: 200), exact)
    }
}
