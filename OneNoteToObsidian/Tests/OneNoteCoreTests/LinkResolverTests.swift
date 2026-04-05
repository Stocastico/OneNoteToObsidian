import XCTest
@testable import OneNoteCore

final class LinkResolverTests: XCTestCase {

    // MARK: - isOneNoteLink

    func testOnenoteScheme() {
        let resolver = LinkResolver()
        XCTAssertTrue(resolver.isOneNoteLink("onenote:https://d.docs.live.net/abc"))
    }

    func testOneNoteComURL() {
        let resolver = LinkResolver()
        XCTAssertTrue(resolver.isOneNoteLink("https://www.onenote.com/path/to/page"))
    }

    func testExternalURL_notOneNote() {
        let resolver = LinkResolver()
        XCTAssertFalse(resolver.isOneNoteLink("https://www.example.com"))
    }

    func testHTTPLink_notOneNote() {
        let resolver = LinkResolver()
        XCTAssertFalse(resolver.isOneNoteLink("http://google.com"))
    }

    // MARK: - extractPageID

    func testExtractPageIDFromQueryParam() {
        let resolver = LinkResolver()
        let href = "https://onenote.com/page?page-id=abc-123-def"
        XCTAssertEqual(resolver.extractPageID(from: href), "abc-123-def")
    }

    func testExtractPageIDAlternativeParamName() {
        let resolver = LinkResolver()
        let href = "https://onenote.com/page?id=my-page-id-value-xxxx"
        XCTAssertEqual(resolver.extractPageID(from: href), "my-page-id-value-xxxx")
    }

    // MARK: - resolve

    func testResolveExternal() {
        let resolver = LinkResolver()
        let result = resolver.resolve(href: "https://example.com")
        XCTAssertEqual(result, .external("https://example.com"))
    }

    func testResolveWikilink() {
        let resolver = LinkResolver(titlesByPageID: ["page-id-001": "My Great Note"], titlesByURL: [:])
        let href = "https://onenote.com/page?page-id=page-id-001"
        let result = resolver.resolve(href: href)
        XCTAssertEqual(result, .wikilink("My Great Note"))
    }

    func testResolveUnresolvableInternal() {
        let resolver = LinkResolver(titlesByPageID: [:], titlesByURL: [:])
        let href = "https://www.onenote.com/page?page-id=unknown-xyz"
        let result = resolver.resolve(href: href)
        if case .unresolvedInternal = result { /* pass */ } else {
            XCTFail("Expected unresolvedInternal, got \(result)")
        }
    }

    func testResolveBySelfURL() {
        let resolver = LinkResolver(titlesByPageID: [:], titlesByURL: ["https://graph.microsoft.com/page/123": "Resolved by URL"])
        let result = resolver.resolve(href: "https://graph.microsoft.com/page/123")
        XCTAssertEqual(result, .wikilink("Resolved by URL"))
    }

    // MARK: - Build from pages

    func testBuildFromPages() {
        let page = Page(
            id: "page1",
            title: "My Page",
            createdDateTime: nil,
            lastModifiedDateTime: nil,
            contentURL: "https://graph.microsoft.com/pages/page1/content",
            selfURL: "https://graph.microsoft.com/pages/page1",
            parentSection: nil
        )
        let resolver = LinkResolver.build(from: [page])
        XCTAssertEqual(resolver.titlesByPageID["page1"], "My Page")
        XCTAssertEqual(resolver.titlesByURL["https://graph.microsoft.com/pages/page1"], "My Page")
    }
}
