import Foundation

enum TrashError: LocalizedError {
    case trashDirectoryUnavailable
    case invalidURL(URL)
    case unsupportedURL(URL)
    case inaccessible(URL)
    case partialFailure([String])

    var errorDescription: String? {
        switch self {
        case .trashDirectoryUnavailable: "The current user Trash directory is unavailable."
        case .invalidURL(let url): "Invalid file URL: \(url.path)"
        case .unsupportedURL(let url): "Unsupported drop: \(url.lastPathComponent)"
        case .inaccessible(let url): "Cannot access: \(url.lastPathComponent)"
        case .partialFailure(let errors): errors.joined(separator: "\n")
        }
    }
}

