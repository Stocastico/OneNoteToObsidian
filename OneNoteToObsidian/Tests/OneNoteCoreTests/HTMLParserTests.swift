import XCTest
@testable import OneNoteCore

final class HTMLParserTests: XCTestCase {

    private let parser = HTMLParser()

    func testSimpleElement() {
        let doc = parser.parse("<p>Hello</p>")
        guard case .document(let children) = doc,
              case .element(let tag, _, let pChildren) = children.first else {
            XCTFail("Expected document > element"); return
        }
        XCTAssertEqual(tag, "p")
        XCTAssertEqual(HTMLNode.element(tag: "p", attributes: [:], children: pChildren).textContent, "Hello")
    }

    func testAttributes() {
        let doc = parser.parse("<a href=\"https://example.com\">link</a>")
        guard case .document(let children) = doc,
              case .element(_, let attrs, _) = children.first else {
            XCTFail("Expected element"); return
        }
        XCTAssertEqual(attrs["href"], "https://example.com")
    }

    func testSelfClosingImg() {
        let doc = parser.parse("<img src=\"pic.png\" />")
        guard case .document(let children) = doc,
              case .element(let tag, let attrs, let imgChildren) = children.first else {
            XCTFail("Expected img element"); return
        }
        XCTAssertEqual(tag, "img")
        XCTAssertEqual(attrs["src"], "pic.png")
        XCTAssertTrue(imgChildren.isEmpty)
    }

    func testVoidBr() {
        let doc = parser.parse("<br>")
        guard case .document(let children) = doc,
              case .element(let tag, _, _) = children.first else {
            XCTFail("Expected br"); return
        }
        XCTAssertEqual(tag, "br")
    }

    func testNestedElements() {
        let doc = parser.parse("<ul><li>one</li><li>two</li></ul>")
        guard case .document(let children) = doc,
              case .element(let tag, _, let listChildren) = children.first else {
            XCTFail(); return
        }
        XCTAssertEqual(tag, "ul")
        XCTAssertEqual(listChildren.count, 2)
    }

    func testTextNode() {
        let doc = parser.parse("just text")
        guard case .document(let children) = doc,
              case .text(let content) = children.first else {
            XCTFail("Expected text node"); return
        }
        XCTAssertEqual(content, "just text")
    }

    func testComment() {
        let doc = parser.parse("<!-- comment -->text")
        guard case .document(let children) = doc else { XCTFail(); return }
        XCTAssertEqual(children.count, 2)
        guard case .comment = children[0] else { XCTFail("Expected comment node"); return }
    }

    func testHTMLEntityInAttribute() {
        let doc = parser.parse("<a href=\"page?a=1&amp;b=2\">link</a>")
        guard case .document(let children) = doc,
              case .element(_, let attrs, _) = children.first else {
            XCTFail(); return
        }
        XCTAssertEqual(attrs["href"], "page?a=1&b=2")
    }

    func testLenientMissingClosingTag() {
        // Should not crash or infinite loop
        let doc = parser.parse("<div><p>unclosed")
        guard case .document(let children) = doc else { XCTFail(); return }
        XCTAssertFalse(children.isEmpty)
    }

    func testFullHTML() {
        let html = """
        <html><head><title>T</title></head>
        <body><h1>Title</h1><p>Body</p></body></html>
        """
        let doc = parser.parse(html)
        XCTAssertEqual(doc.textContent.trimmingCharacters(in: .whitespacesAndNewlines), "TitleBody")
    }
}
