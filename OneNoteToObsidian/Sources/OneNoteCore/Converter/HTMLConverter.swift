import Foundation

// MARK: - Conversion context

public struct ConversionContext: Sendable {
    /// Page title (used for default image names)
    public var pageTitle: String
    /// All page titles in the import run, keyed by OneNote page ID
    public var pageTitlesByID: [String: String]
    /// Mapping of OneNote resource URL → local attachment relative path (populated during conversion)
    public var resourceURLToLocalPath: [String: String]
    /// Relative path from the note's directory to the vault root (for attachment links)
    public var pathToVaultRoot: String

    public init(
        pageTitle: String = "",
        pageTitlesByID: [String: String] = [:],
        resourceURLToLocalPath: [String: String] = [:],
        pathToVaultRoot: String = "../"
    ) {
        self.pageTitle = pageTitle
        self.pageTitlesByID = pageTitlesByID
        self.resourceURLToLocalPath = resourceURLToLocalPath
        self.pathToVaultRoot = pathToVaultRoot
    }
}

// MARK: - Main converter

/// Converts OneNote HTML page content to Obsidian-flavoured Markdown.
public struct HTMLToMarkdownConverter {

    private let parser = HTMLParser()

    public init() {}

    /// Convert raw HTML string to Markdown.
    /// - Parameters:
    ///   - html: OneNote page HTML
    ///   - context: Page-level context (title lookup, resource map)
    /// - Returns: Markdown string
    public func convert(_ html: String, context: ConversionContext = ConversionContext()) -> String {
        let doc = parser.parse(html)
        var ctx = context
        let md = renderNode(doc, context: &ctx, listDepth: 0, listOrdered: false)
        return cleanupMarkdown(md)
    }

    // MARK: - Node rendering

    private func renderNode(_ node: HTMLNode, context: inout ConversionContext, listDepth: Int, listOrdered: Bool) -> String {
        switch node {
        case .document(let children):
            return renderChildren(children, context: &context, listDepth: listDepth, listOrdered: listOrdered)

        case .text(let t):
            return t

        case .comment, .raw:
            return ""

        case .element(let tag, let attrs, let children):
            return renderElement(tag: tag, attrs: attrs, children: children, context: &context, listDepth: listDepth, listOrdered: listOrdered)
        }
    }

    private func renderChildren(_ children: [HTMLNode], context: inout ConversionContext, listDepth: Int, listOrdered: Bool) -> String {
        children.map { renderNode($0, context: &context, listDepth: listDepth, listOrdered: listOrdered) }.joined()
    }

    // swiftlint:disable cyclomatic_complexity function_body_length
    private func renderElement(tag: String, attrs: [String: String], children: [HTMLNode], context: inout ConversionContext, listDepth: Int, listOrdered: Bool) -> String {

        let innerText = { [self] in
            self.renderChildren(children, context: &context, listDepth: listDepth, listOrdered: listOrdered)
        }

        switch tag {

        // --- Document structure ---
        case "html", "body":
            return innerText()

        case "head", "style", "script":
            return ""

        // --- Headings ---
        case "h1": return "\n\n# \(innerText().trimmingCharacters(in: .whitespacesAndNewlines))\n\n"
        case "h2": return "\n\n## \(innerText().trimmingCharacters(in: .whitespacesAndNewlines))\n\n"
        case "h3": return "\n\n### \(innerText().trimmingCharacters(in: .whitespacesAndNewlines))\n\n"
        case "h4": return "\n\n#### \(innerText().trimmingCharacters(in: .whitespacesAndNewlines))\n\n"
        case "h5": return "\n\n##### \(innerText().trimmingCharacters(in: .whitespacesAndNewlines))\n\n"
        case "h6": return "\n\n###### \(innerText().trimmingCharacters(in: .whitespacesAndNewlines))\n\n"

        // --- Block elements ---
        case "p":
            let inner = innerText().trimmingCharacters(in: .whitespacesAndNewlines)
            if inner.isEmpty { return "\n\n" }
            return "\n\n\(inner)\n\n"

        case "div":
            // OneNote checkboxes: <div data-tag="to-do">
            let dataTag = attrs["data-tag"] ?? ""
            if dataTag.contains("to-do") {
                let checked = dataTag.contains("to-do:checked") ? "x" : " "
                let inner = innerText().trimmingCharacters(in: .whitespacesAndNewlines)
                return "\n- [\(checked)] \(inner)"
            }
            return innerText()

        case "blockquote":
            let lines = innerText().components(separatedBy: "\n")
            return "\n\n" + lines.map { "> \($0)" }.joined(separator: "\n") + "\n\n"

        case "pre":
            let codeContent = extractCodeContent(children)
            let lang = extractCodeLanguage(children)
            return "\n\n```\(lang)\n\(codeContent)\n```\n\n"

        case "hr":
            return "\n\n---\n\n"

        case "br":
            return "  \n"

        // --- Inline formatting ---
        case "strong", "b":
            let inner = innerText()
            guard !inner.trimmingCharacters(in: .whitespaces).isEmpty else { return inner }
            return "**\(inner)**"

        case "em", "i":
            let inner = innerText()
            guard !inner.trimmingCharacters(in: .whitespaces).isEmpty else { return inner }
            return "*\(inner)*"

        case "s", "strike", "del":
            return "~~\(innerText())~~"

        case "u":
            // Obsidian doesn't have native underline – use HTML passthrough
            return "<u>\(innerText())</u>"

        case "sup":
            return "<sup>\(innerText())</sup>"

        case "sub":
            return "<sub>\(innerText())</sub>"

        case "code":
            let inner = innerText()
            // Inline code – don't double-wrap if already inside <pre>
            return "`\(inner)`"

        case "mark":
            return "==\(innerText())=="

        // --- Span – inspect styles ---
        case "span":
            let styleMap = styleMapFromAttrs(attrs)
            var inner = innerText()

            if styleMap["font-weight"] == "bold" || (styleMap["font-weight"].flatMap { Int($0) } ?? 0) >= 700 {
                inner = "**\(inner)**"
            }
            if styleMap["font-style"] == "italic" {
                inner = "*\(inner)*"
            }
            if styleMap["text-decoration"]?.contains("line-through") == true {
                inner = "~~\(inner)~~"
            }
            if styleMap["text-decoration"]?.contains("underline") == true {
                inner = "<u>\(inner)</u>"
            }
            return inner

        // --- Links ---
        case "a":
            let href = attrs["href"] ?? ""
            let inner = innerText()
            return renderLink(href: href, text: inner, context: &context)

        // --- Images ---
        case "img":
            let src = attrs["src"] ?? attrs["data-src-type"] ?? ""
            let alt = attrs["alt"] ?? ""
            return renderImage(src: src, alt: alt, context: &context)

        // --- Lists ---
        case "ul":
            return renderList(children: children, ordered: false, depth: listDepth, context: &context)

        case "ol":
            return renderList(children: children, ordered: true, depth: listDepth, context: &context)

        case "li":
            let prefix: String
            let indent = String(repeating: "  ", count: listDepth)
            if listOrdered {
                prefix = "\(indent)1. "
            } else {
                prefix = "\(indent)- "
            }
            let inner = innerText().trimmingCharacters(in: .whitespacesAndNewlines)
            return "\n\(prefix)\(inner)"

        // --- Tables ---
        case "table":
            return renderTable(children: children, context: &context)

        case "figure":
            // OneNote wraps images in <figure>
            return innerText()

        case "figcaption":
            let inner = innerText().trimmingCharacters(in: .whitespacesAndNewlines)
            return inner.isEmpty ? "" : "\n*\(inner)*"

        // --- Object/embed (attachments) ---
        case "object":
            let dataAttr = attrs["data"] ?? ""
            let typeAttr = attrs["type"] ?? ""
            let nameAttr = attrs["data-attachment"] ?? attrs["alt"] ?? "attachment"
            return renderAttachment(src: dataAttr, name: nameAttr, mimeType: typeAttr, context: &context)

        default:
            return innerText()
        }
    }
    // swiftlint:enable cyclomatic_complexity function_body_length

    // MARK: - Helpers

    private func renderLink(href: String, text: String, context: inout ConversionContext) -> String {
        guard !href.isEmpty else { return text }

        // OneNote internal links contain "onenote:" scheme or "microsoft.com/en-us/microsoft-365"
        if href.hasPrefix("onenote:") || href.contains("onenote.com") || href.contains("microsoft.com/en-us/microsoft-365") {
            // Try to resolve to a wikilink
            if let pageID = extractOneNotePageID(from: href),
               let title = context.pageTitlesByID[pageID] {
                return "[[\(title)]]"
            }
            // Fall back to text only (link is not accessible outside OneNote)
            return text
        }

        let displayText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if displayText.isEmpty { return "[\(href)](\(href))" }
        return "[\(displayText)](\(href))"
    }

    private func renderImage(src: String, alt: String, context: inout ConversionContext) -> String {
        guard !src.isEmpty else { return "" }

        // If we have a local path mapping (set by ImageHandler)
        if let localPath = context.resourceURLToLocalPath[src] {
            return "![\(alt)](\(localPath))"
        }

        // External URL – embed directly
        if src.hasPrefix("http://") || src.hasPrefix("https://") {
            return "![\(alt)](\(src))"
        }

        // Resource reference (e.g. "Resources/1-abc123") – placeholder
        let name = URL(string: src)?.lastPathComponent ?? src
        return "![\(alt)](attachments/\(name))"
    }

    private func renderAttachment(src: String, name: String, mimeType: String, context: inout ConversionContext) -> String {
        if let localPath = context.resourceURLToLocalPath[src] {
            return "![\(name)](\(localPath))"
        }
        return "[\(name)](\(src))"
    }

    private func renderList(children: [HTMLNode], ordered: Bool, depth: Int, context: inout ConversionContext) -> String {
        var result = (depth == 0) ? "\n" : ""
        for child in children {
            if case .element(let tag, let attrs, let listChildren) = child, tag == "li" {
                let prefix = ordered ? "\(String(repeating: "  ", count: depth))1. " : "\(String(repeating: "  ", count: depth))- "
                var innerParts: [String] = []
                for c in listChildren {
                    if case .element(let t, _, _) = c, (t == "ul" || t == "ol") {
                        // Nested list
                        innerParts.append(renderList(children: [c], ordered: t == "ol", depth: depth + 1, context: &context))
                    } else {
                        innerParts.append(renderNode(c, context: &context, listDepth: depth, listOrdered: ordered))
                    }
                }
                let inner = innerParts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
                result += "\n\(prefix)\(inner)"
                _ = attrs
            } else {
                result += renderNode(child, context: &context, listDepth: depth, listOrdered: ordered)
            }
        }
        if depth == 0 { result += "\n" }
        return result
    }

    private func renderTable(children: [HTMLNode], context: inout ConversionContext) -> String {
        var rows: [[String]] = []
        collectTableRows(children, rows: &rows, context: &context)
        guard !rows.isEmpty else { return "" }

        let colCount = rows.map(\.count).max() ?? 0
        guard colCount > 0 else { return "" }

        // Pad short rows
        let paddedRows = rows.map { row -> [String] in
            var r = row
            while r.count < colCount { r.append("") }
            return r
        }

        var md = "\n\n"
        // Header row
        md += "| " + paddedRows[0].joined(separator: " | ") + " |\n"
        // Separator
        md += "| " + Array(repeating: "---", count: colCount).joined(separator: " | ") + " |\n"
        // Data rows
        for row in paddedRows.dropFirst() {
            md += "| " + row.joined(separator: " | ") + " |\n"
        }
        md += "\n"
        return md
    }

    private func collectTableRows(_ nodes: [HTMLNode], rows: inout [[String]], context: inout ConversionContext) {
        for node in nodes {
            guard case .element(let tag, _, let children) = node else { continue }
            if tag == "tr" {
                var cells: [String] = []
                for c in children {
                    if case .element(let ct, _, _) = c, (ct == "td" || ct == "th") {
                        let text = renderNode(c, context: &context, listDepth: 0, listOrdered: false)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .replacingOccurrences(of: "|", with: "\\|")
                        cells.append(text)
                    }
                }
                if !cells.isEmpty { rows.append(cells) }
            } else {
                collectTableRows(children, rows: &rows, context: &context)
            }
        }
    }

    private func extractCodeContent(_ children: [HTMLNode]) -> String {
        // Prefer inner <code> element
        for child in children {
            if case .element(let tag, _, let codeChildren) = child, tag == "code" {
                return HTMLNode.element(tag: "code", attributes: [:], children: codeChildren).textContent
            }
        }
        return HTMLNode.document(children: children).textContent
    }

    private func extractCodeLanguage(_ children: [HTMLNode]) -> String {
        for child in children {
            if case .element(let tag, let attrs, _) = child, tag == "code" {
                let cls = attrs["class"] ?? ""
                if let langPart = cls.split(separator: " ").first(where: { $0.hasPrefix("language-") }) {
                    return String(langPart.dropFirst("language-".count))
                }
            }
        }
        return ""
    }

    private func extractOneNotePageID(from href: String) -> String? {
        // OneNote deep links often contain page IDs in the path segment
        // Format: https://.../{pageID}?...
        guard let url = URL(string: href) else { return nil }
        // Try query parameter id=
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let idParam = components.queryItems?.first(where: { $0.name == "id" || $0.name == "page-id" }) {
            return idParam.value
        }
        // Try last path component
        let lastComponent = url.lastPathComponent
        if lastComponent.count > 20 { return lastComponent }
        return nil
    }

    private func styleMapFromAttrs(_ attrs: [String: String]) -> [String: String] {
        guard let style = attrs["style"] else { return [:] }
        var result: [String: String] = [:]
        for part in style.split(separator: ";") {
            let kv = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if kv.count == 2 { result[kv[0].lowercased()] = kv[1].lowercased() }
        }
        return result
    }

    // MARK: - Post-processing

    private func cleanupMarkdown(_ md: String) -> String {
        var result = md

        // Collapse 3+ consecutive blank lines into 2
        if let regex = try? NSRegularExpression(pattern: "\n{3,}", options: []) {
            result = regex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: "\n\n"
            )
        }

        // Trim leading/trailing whitespace
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)

        return result
    }
}
