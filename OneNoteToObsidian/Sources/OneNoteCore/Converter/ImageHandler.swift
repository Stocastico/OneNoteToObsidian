import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// Downloads images and other resource attachments from OneNote
/// and stores them in the vault's attachments folder.
public actor ImageHandler {

    private let session: URLSession
    private let attachmentsURL: URL
    private var downloadedURLs: [String: String] = [:]   // sourceURL → localPath

    public init(attachmentsURL: URL, session: URLSession = .shared) {
        self.attachmentsURL = attachmentsURL
        self.session = session
    }

    /// Downloads a resource and returns the relative path to the stored file.
    /// - Parameters:
    ///   - resourceURL: Full URL to the OneNote resource endpoint
    ///   - suggestedName: Filename hint (may be overridden by content-disposition)
    ///   - accessToken: Bearer token for Graph API
    /// - Returns: Relative path from vault root (e.g. `_attachments/image1.png`)
    public func download(
        resourceURL: String,
        suggestedName: String?,
        accessToken: String
    ) async throws -> String {
        if let cached = downloadedURLs[resourceURL] {
            return cached
        }

        guard let url = URL(string: resourceURL) else {
            throw ImportError.invalidURL(resourceURL)
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ImportError.httpError((response as? HTTPURLResponse)?.statusCode ?? 0, resourceURL)
        }

        let ext = extensionForResponse(response as? HTTPURLResponse, data: data, hint: suggestedName)
        let baseName = (suggestedName.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? UUID().uuidString)
        let filename = sanitizeFilename("\(baseName).\(ext)")

        let destURL = uniqueURL(base: attachmentsURL.appendingPathComponent(filename))
        try FileManager.default.createDirectory(at: attachmentsURL, withIntermediateDirectories: true)
        try data.write(to: destURL)

        let relativePath = "_attachments/\(destURL.lastPathComponent)"
        downloadedURLs[resourceURL] = relativePath
        return relativePath
    }

    // MARK: - Helpers

    private func extensionForResponse(_ response: HTTPURLResponse?, data: Data, hint: String?) -> String {
        // 1. Try from hint
        if let hint = hint {
            let ext = URL(fileURLWithPath: hint).pathExtension
            if !ext.isEmpty { return ext }
        }
        // 2. Try Content-Type header
        if let ct = response?.value(forHTTPHeaderField: "Content-Type")?.lowercased() {
            let mime = ct.split(separator: ";").first.map(String.init) ?? ct
            if let ext = mimeToExtension(mime.trimmingCharacters(in: .whitespaces)) { return ext }
        }
        // 3. Sniff magic bytes
        if data.count >= 4 {
            let magic = data.prefix(4)
            if magic.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
            if magic.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
            if magic.starts(with: [0x47, 0x49, 0x46]) { return "gif" }
            if magic.starts(with: [0x52, 0x49, 0x46, 0x46]) { return "webp" }
            if magic.starts(with: [0x25, 0x50, 0x44, 0x46]) { return "pdf" }
        }
        return "bin"
    }

    private func mimeToExtension(_ mime: String) -> String? {
        let map: [String: String] = [
            "image/jpeg": "jpg", "image/jpg": "jpg",
            "image/png": "png", "image/gif": "gif",
            "image/webp": "webp", "image/svg+xml": "svg",
            "application/pdf": "pdf",
            "application/msword": "doc",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document": "docx",
            "application/vnd.ms-excel": "xls",
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet": "xlsx",
            "text/plain": "txt",
        ]
        return map[mime]
    }

    private func uniqueURL(base: URL) -> URL {
        guard FileManager.default.fileExists(atPath: base.path) else { return base }
        let dir = base.deletingLastPathComponent()
        let ext = base.pathExtension
        let name = base.deletingPathExtension().lastPathComponent
        var counter = 2
        while true {
            let candidate = dir.appendingPathComponent("\(name)-\(counter).\(ext)")
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            counter += 1
        }
    }
}

// MARK: - Filename sanitisation (shared utility)

/// Removes characters that are invalid in macOS/Linux filenames.
public func sanitizeFilename(_ name: String) -> String {
    let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|")
        .union(.controlCharacters)
    let sanitized = name.unicodeScalars
        .map { invalid.contains($0) ? "_" : Character($0) }
        .map(String.init)
        .joined()
    // Trim dots and spaces from start/end
    let trimmed = sanitized.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    return trimmed.isEmpty ? "untitled" : trimmed
}

/// Truncates a string to the given byte length (UTF-8), preserving whole characters.
public func truncateFilename(_ name: String, maxBytes: Int = 200) -> String {
    guard name.utf8.count > maxBytes else { return name }
    var result = name
    while result.utf8.count > maxBytes && !result.isEmpty {
        result.removeLast()
    }
    return result
}
