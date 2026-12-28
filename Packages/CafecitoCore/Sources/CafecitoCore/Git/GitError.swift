import Foundation

public enum GitError: Error, Equatable, Sendable, LocalizedError {
    case gitNotInstalled
    case notARepository(folder: String)
    case folderUnavailable(folder: String)
    case timedOut(seconds: Int)
    case failed(status: Int32, message: String)
    case outputTooLarge(limit: Int)
    case unexpectedOutput
    case cancelled

    public var message: String {
        switch self {
        case .gitNotInstalled:
            "Git is not installed."
        case let .notARepository(folder):
            "\(folder) is not a Git repository."
        case let .folderUnavailable(folder):
            "The folder \(folder) is unavailable."
        case let .timedOut(seconds):
            "Git timed out after \(seconds) seconds."
        case let .failed(status, message):
            message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "git exited with status \(status)"
                : message.trimmingCharacters(in: .whitespacesAndNewlines)
        case let .outputTooLarge(limit):
            limit >= 1024 * 1024
                ? "Git produced more than \(limit / (1024 * 1024)) MB of output."
                : "Git produced more than \(limit) bytes of output."
        case .unexpectedOutput:
            "Git returned unexpected output."
        case .cancelled:
            "The Git request was cancelled."
        }
    }

    public var errorDescription: String? { message }
}
