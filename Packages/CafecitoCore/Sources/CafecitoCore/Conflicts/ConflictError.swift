import Foundation

public enum ConflictError: Error, Equatable, Sendable, LocalizedError {
    case notConflicted(path: String)
    case git(GitError)
    case unsupported(String)

    public var errorDescription: String? {
        switch self {
        case let .notConflicted(path): "\(path) is not conflicted."
        case let .git(error): error.message
        case let .unsupported(reason): reason
        }
    }
}
