import Foundation

// MARK: - HTML Node model

/// Lightweight HTML DOM used by the converter
indirect public enum HTMLNode: Sendable {
    case document(children: [HTMLNode])
    case element(tag: String, attributes: [String: String], children: [HTMLNode])
    case text(String)
    case comment(String)
    case raw(String) // unparsable fragment
}

// MARK: - Attribute helpers

extension HTMLNode {
    /// For `.element` nodes: returns the named attribute value
    public func attribute(_ name: String) -> String? {
        guard case .element(_, let attrs, _) = self else { return nil }
        return attrs[name.lowercased()]
    }

    /// CSS style parsed into key/value pairs
    public func styleMap() -> [String: String] {
        guard let style = attribute("style") else { return [:] }
        var result: [String: String] = [:]
        for part in style.split(separator: ";") {
            let kv = part.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if kv.count == 2 {
                result[kv[0].lowercased()] = kv[1].lowercased()
            }
        }
        return result
    }

    public var tagName: String? {
        guard case .element(let tag, _, _) = self else { return nil }
        return tag.lowercased()
    }

    public var children: [HTMLNode] {
        switch self {
        case .document(let c): return c
        case .element(_, _, let c): return c
        default: return []
        }
    }

    public var textContent: String {
        switch self {
        case .text(let t): return t
        case .document(let c), .element(_, _, let c):
            return c.map(\.textContent).joined()
        default: return ""
        }
    }
}
