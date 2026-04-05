import Foundation

public enum ImportError: LocalizedError, Sendable {
    case invalidURL(String)
    case httpError(Int, String)
    case notFound(String)
    case rateLimited(TimeInterval)
    case keychainError(OSStatus)
    case vaultWriteError(String)
    case conversionError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL(let u): return "Invalid URL: \(u)"
        case .httpError(let code, let url): return "HTTP \(code) for \(url)"
        case .notFound(let url): return "Not found: \(url)"
        case .rateLimited(let after): return "Rate limited – retry after \(Int(after))s"
        case .keychainError(let status): return "Keychain error: \(status)"
        case .vaultWriteError(let msg): return "Vault write error: \(msg)"
        case .conversionError(let msg): return "Conversion error: \(msg)"
        }
    }
}
