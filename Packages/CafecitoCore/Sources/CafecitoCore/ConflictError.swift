import Foundation

public enum ConflictError: Error, Equatable, Sendable, LocalizedError {
    case notConflicted(path: String)
    case git(GitError)
    case unsupported(String)

    public var errorDescription: String? {
        switch self {
        case .notConflicted(let path): "\(path) is not conflicted."
        case .git(let error): error.message
        case .unsupported(let reason): reason
        }
    }
}
