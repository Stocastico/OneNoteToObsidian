import XCTest
@testable import OneNoteCore

final class HTMLConverterTests: XCTestCase {

    private let converter = HTMLToMarkdownConverter()

    // MARK: - Headings

    func testH1() {
        let md = converter.convert("<h1>Hello World</h1>")
        XCTAssertTrue(md.contains("# Hello World"), "Expected H1 markdown, got: \(md)")
    }

    func testH2() {
        let md = converter.convert("<h2>Section Title</h2>")
        XCTAssertTrue(md.contains("## Section Title"))
    }

    func testH6() {
        let md = converter.convert("<h6>Tiny heading</h6>")
        XCTAssertTrue(md.contains("###### Tiny heading"))
    }

    // MARK: - Inline formatting

    func testBold() {
        let md = converter.convert("<p><b>bold text</b></p>")
        XCTAssertTrue(md.contains("**bold text**"))
    }

    func testStrong() {
        let md = converter.convert("<strong>important</strong>")
        XCTAssertTrue(md.contains("**important**"))
    }

    func testItalic() {
        let md = converter.convert("<em>italic</em>")
        XCTAssertTrue(md.contains("*italic*"))
    }

    func testStrikethrough() {
        let md = converter.convert("<s>deleted</s>")
        XCTAssertTrue(md.contains("~~deleted~~"))
    }

    func testUnderline() {
        let md = converter.convert("<u>underline</u>")
        XCTAssertTrue(md.contains("<u>underline</u>"))
    }

    func testInlineCode() {
        let md = converter.convert("<code>var x = 1</code>")
        XCTAssertTrue(md.contains("`var x = 1`"))
    }

    // MARK: - Links

    func testExternalLink() {
        let md = converter.convert("<a href=\"https://example.com\">Click here</a>")
        XCTAssertTrue(md.contains("[Click here](https://example.com)"))
    }

    func testOneNoteInternalLink_noResolution() {
        // Without a page map, internal links should return just the text
        let md = converter.convert("<a href=\"onenote:https://onenote.com/somepage\">My Page</a>")
        // Should NOT produce a URL link but may produce [[My Page]] or just text
        XCTAssertFalse(md.contains("](onenote:"), "Internal OneNote links should not be kept as URLs")
    }

    func testOneNoteInternalLink_withResolution() {
        let pages: [String: String] = ["page123": "My Page"]
        var ctx = ConversionContext(pageTitle: "Test", pageTitlesByID: pages)
        let md = converter.convert("<a href=\"https://onenote.com/x?page-id=page123\">My Page</a>", context: ctx)
        XCTAssertTrue(md.contains("[[My Page]]"), "Resolved internal link should become wikilink, got: \(md)")
        _ = ctx
    }

    // MARK: - Images

    func testExternalImage() {
        let md = converter.convert("<img src=\"https://example.com/pic.jpg\" alt=\"photo\">")
        XCTAssertTrue(md.contains("![photo](https://example.com/pic.jpg)"))
    }

    func testLocalImageMapping() {
        var ctx = ConversionContext()
        ctx.resourceURLToLocalPath["https://graph.microsoft.com/resource/123"] = "_attachments/image.png"
        let md = converter.convert("<img src=\"https://graph.microsoft.com/resource/123\" alt=\"\">", context: ctx)
        XCTAssertTrue(md.contains("![](_attachments/image.png)"))
    }

    // MARK: - Lists

    func testUnorderedList() {
        let md = converter.convert("<ul><li>Apple</li><li>Banana</li></ul>")
        XCTAssertTrue(md.contains("- Apple"))
        XCTAssertTrue(md.contains("- Banana"))
    }

    func testOrderedList() {
        let md = converter.convert("<ol><li>First</li><li>Second</li></ol>")
        XCTAssertTrue(md.contains("1. First"))
        XCTAssertTrue(md.contains("1. Second"))
    }

    func testNestedList() {
        let md = converter.convert("<ul><li>Parent<ul><li>Child</li></ul></li></ul>")
        XCTAssertTrue(md.contains("- Parent"))
        XCTAssertTrue(md.contains("  - Child"), "Expected indented child, got: \(md)")
    }

    // MARK: - Tables

    func testSimpleTable() {
        let html = """
        <table>
          <tr><th>Name</th><th>Age</th></tr>
          <tr><td>Alice</td><td>30</td></tr>
        </table>
        """
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("| Name |"), "Expected table header, got: \(md)")
        XCTAssertTrue(md.contains("| --- |"))
        XCTAssertTrue(md.contains("| Alice |"))
    }

    func testTableCellPipeEscape() {
        let html = "<table><tr><td>A | B</td></tr></table>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("A \\| B"), "Pipe inside cell should be escaped, got: \(md)")
    }

    // MARK: - Code blocks

    func testCodeBlock() {
        let html = "<pre><code>def hello():\n    print('hi')</code></pre>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("```"))
        XCTAssertTrue(md.contains("def hello()"))
    }

    func testCodeBlockWithLanguage() {
        let html = "<pre><code class=\"language-python\">x = 1</code></pre>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("```python"))
    }

    // MARK: - Blockquote

    func testBlockquote() {
        let md = converter.convert("<blockquote>cited text</blockquote>")
        XCTAssertTrue(md.contains("> cited text"))
    }

    // MARK: - Horizontal rule

    func testHorizontalRule() {
        let md = converter.convert("<hr>")
        XCTAssertTrue(md.contains("---"))
    }

    // MARK: - Line break

    func testLineBreak() {
        let md = converter.convert("Hello<br>World")
        XCTAssertTrue(md.contains("  \n"), "Expected soft line break, got: \(md)")
    }

    // MARK: - Checkboxes (OneNote to-do tags)

    func testCheckboxUnchecked() {
        let html = "<div data-tag=\"to-do\">Buy milk</div>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("- [ ] Buy milk"), "Expected unchecked task, got: \(md)")
    }

    func testCheckboxChecked() {
        let html = "<div data-tag=\"to-do:checked\">Done thing</div>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("- [x] Done thing"), "Expected checked task, got: \(md)")
    }

    // MARK: - HTML entities

    func testHTMLEntities() {
        let md = converter.convert("<p>&amp; &lt; &gt; &quot;</p>")
        XCTAssertTrue(md.contains("& < > \""), "Expected decoded entities, got: \(md)")
    }

    func testNBSP() {
        let md = converter.convert("<p>hello&nbsp;world</p>")
        XCTAssertTrue(md.contains("hello"))
        XCTAssertTrue(md.contains("world"))
    }

    // MARK: - Cleanup

    func testExcessiveNewlinesCollapsed() {
        let html = "<p>A</p><p></p><p></p><p></p><p>B</p>"
        let md = converter.convert(html)
        // Should not have more than 2 consecutive newlines
        XCTAssertFalse(md.contains("\n\n\n"))
    }

    // MARK: - Span style

    func testSpanBoldStyle() {
        let html = "<span style=\"font-weight: bold\">styled bold</span>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("**styled bold**"))
    }

    func testSpanItalicStyle() {
        let html = "<span style=\"font-style: italic\">styled italic</span>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("*styled italic*"))
    }

    func testSpanStrikethroughStyle() {
        let html = "<span style=\"text-decoration: line-through\">struck</span>"
        let md = converter.convert(html)
        XCTAssertTrue(md.contains("~~struck~~"))
    }
}
