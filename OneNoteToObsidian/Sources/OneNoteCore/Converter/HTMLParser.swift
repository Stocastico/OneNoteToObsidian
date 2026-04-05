import Foundation

/// Simple, lenient HTML parser for OneNote page content.
/// Does not validate – produces a best-effort DOM tree.
public struct HTMLParser {

    public init() {}

    public func parse(_ html: String) -> HTMLNode {
        var index = html.startIndex
        let nodes = parseChildren(in: html, from: &index, stopTags: [])
        return .document(children: nodes)
    }

    // MARK: - Private

    private func parseChildren(in html: String, from index: inout String.Index, stopTags: Set<String>) -> [HTMLNode] {
        var nodes: [HTMLNode] = []
        while index < html.endIndex {
            if html[index...].hasPrefix("</") {
                // Closing tag – peek and stop if it's one of our stop tags
                let tagName = peekClosingTag(in: html, from: index)
                if stopTags.contains(tagName.lowercased()) { break }
                // Consume unknown closing tag
                consumeClosingTag(in: html, from: &index)
            } else if html[index...].hasPrefix("<!--") {
                nodes.append(parseComment(in: html, from: &index))
            } else if html[index...].hasPrefix("<") {
                if let element = parseElement(in: html, from: &index, stopTags: stopTags) {
                    nodes.append(element)
                }
            } else {
                nodes.append(parseText(in: html, from: &index))
            }
        }
        return nodes
    }

    private func parseText(in html: String, from index: inout String.Index) -> HTMLNode {
        var end = index
        while end < html.endIndex && html[end] != "<" {
            end = html.index(after: end)
        }
        let raw = String(html[index..<end])
        index = end
        return .text(decodeHTMLEntities(raw))
    }

    private func parseComment(in html: String, from index: inout String.Index) -> HTMLNode {
        guard let end = html.range(of: "-->", range: index..<html.endIndex) else {
            index = html.endIndex
            return .comment("")
        }
        let content = String(html[html.index(index, offsetBy: 4)..<end.lowerBound])
        index = end.upperBound
        return .comment(content)
    }

    private func parseElement(in html: String, from index: inout String.Index, stopTags: Set<String>) -> HTMLNode? {
        guard html[index] == "<" else { return nil }
        let start = index
        index = html.index(after: index)
        guard index < html.endIndex else { return nil }

        // Parse tag name
        var tagEnd = index
        while tagEnd < html.endIndex && !html[tagEnd].isWhitespace && html[tagEnd] != ">" && html[tagEnd] != "/" {
            tagEnd = html.index(after: tagEnd)
        }
        let tagName = String(html[index..<tagEnd]).lowercased()
        guard !tagName.isEmpty else {
            // Not a real tag – treat < as text
            return .text("<")
        }
        index = tagEnd

        // Skip whitespace
        skipWhitespace(in: html, from: &index)

        // Parse attributes
        var attrs: [String: String] = [:]
        while index < html.endIndex && html[index] != ">" && html[index] != "/" {
            if let (k, v) = parseAttribute(in: html, from: &index) {
                attrs[k] = v
            }
            skipWhitespace(in: html, from: &index)
        }

        // Self-closing or void element?
        let isSelfClosing = index < html.endIndex && html[index] == "/"
        if isSelfClosing { index = html.index(after: index) }

        // Consume >
        if index < html.endIndex && html[index] == ">" {
            index = html.index(after: index)
        }

        let voidTags: Set<String> = ["area","base","br","col","embed","hr","img","input",
                                      "link","meta","param","source","track","wbr"]
        if isSelfClosing || voidTags.contains(tagName) {
            return .element(tag: tagName, attributes: attrs, children: [])
        }

        // Parse children until we hit </tagName>
        let childStops = stopTags.union([tagName])
        let children = parseChildren(in: html, from: &index, stopTags: childStops)
        consumeClosingTag(in: html, from: &index) // eat </tagName>
        _ = start
        return .element(tag: tagName, attributes: attrs, children: children)
    }

    private func parseAttribute(in html: String, from index: inout String.Index) -> (String, String)? {
        // Attribute name
        var end = index
        while end < html.endIndex && !html[end].isWhitespace && html[end] != "=" && html[end] != ">" && html[end] != "/" {
            end = html.index(after: end)
        }
        guard end > index else {
            if index < html.endIndex { index = html.index(after: index) }
            return nil
        }
        let name = String(html[index..<end]).lowercased()
        index = end
        skipWhitespace(in: html, from: &index)

        guard index < html.endIndex && html[index] == "=" else {
            return (name, "")
        }
        index = html.index(after: index) // consume =
        skipWhitespace(in: html, from: &index)

        guard index < html.endIndex else { return (name, "") }

        let quote = html[index]
        if quote == "\"" || quote == "'" {
            index = html.index(after: index)
            var valEnd = index
            while valEnd < html.endIndex && html[valEnd] != quote {
                valEnd = html.index(after: valEnd)
            }
            let value = decodeHTMLEntities(String(html[index..<valEnd]))
            if valEnd < html.endIndex { index = html.index(after: valEnd) }
            return (name, value)
        } else {
            // Unquoted value
            var valEnd = index
            while valEnd < html.endIndex && !html[valEnd].isWhitespace && html[valEnd] != ">" {
                valEnd = html.index(after: valEnd)
            }
            let value = decodeHTMLEntities(String(html[index..<valEnd]))
            index = valEnd
            return (name, value)
        }
    }

    private func peekClosingTag(in html: String, from index: String.Index) -> String {
        guard html[index...].hasPrefix("</") else { return "" }
        var i = html.index(index, offsetBy: 2)
        var name = ""
        while i < html.endIndex && html[i] != ">" && !html[i].isWhitespace {
            name.append(html[i])
            i = html.index(after: i)
        }
        return name.lowercased()
    }

    private func consumeClosingTag(in html: String, from index: inout String.Index) {
        guard html[index...].hasPrefix("</") else { return }
        while index < html.endIndex && html[index] != ">" {
            index = html.index(after: index)
        }
        if index < html.endIndex { index = html.index(after: index) }
    }

    private func skipWhitespace(in html: String, from index: inout String.Index) {
        while index < html.endIndex && html[index].isWhitespace {
            index = html.index(after: index)
        }
    }

    // MARK: - HTML Entity decoding

    static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "nbsp": "\u{00A0}", "ndash": "–", "mdash": "—",
        "lsquo": "\u{2018}", "rsquo": "\u{2019}", "ldquo": "\u{201C}", "rdquo": "\u{201D}",
        "hellip": "…", "bull": "•", "copy": "©", "reg": "®", "trade": "™",
        "euro": "€", "pound": "£", "yen": "¥",
    ]

    private func decodeHTMLEntities(_ text: String) -> String {
        var result = text
        // Named entities
        for (name, char) in Self.entities {
            result = result.replacingOccurrences(of: "&\(name);", with: char)
        }
        // Numeric decimal: &#NNN;
        let decPattern = #"&#(\d+);"#
        if let regex = try? NSRegularExpression(pattern: decPattern) {
            let nsResult = result as NSString
            let matches = regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                if let range = Range(match.range(at: 1), in: result),
                   let code = Int(result[range]),
                   let scalar = Unicode.Scalar(code) {
                    let fullRange = Range(match.range, in: result)!
                    result.replaceSubrange(fullRange, with: String(scalar))
                }
                _ = nsResult
            }
        }
        // Numeric hex: &#xNNN;
        let hexPattern = #"&#x([0-9a-fA-F]+);"#
        if let regex = try? NSRegularExpression(pattern: hexPattern) {
            let matches = regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                if let range = Range(match.range(at: 1), in: result),
                   let code = UInt32(result[range], radix: 16),
                   let scalar = Unicode.Scalar(code) {
                    let fullRange = Range(match.range, in: result)!
                    result.replaceSubrange(fullRange, with: String(scalar))
                }
            }
        }
        return result
    }
}
