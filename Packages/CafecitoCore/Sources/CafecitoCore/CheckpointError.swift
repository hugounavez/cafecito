import Foundation

public enum CheckpointError: Error, Equatable, Sendable, LocalizedError {
    case notARepository(folder: String)
    case bareRepository
    case unbornHead
    case operationInProgress(String)
    case identityMissing(gitMessage: String)
    case nameTaken
    case git(GitError)
    case unexpectedOutput

    public init(_ error: GitError) {
        if case let .notARepository(folder) = error {
            self = .notARepository(folder: folder)
        } else {
            self = .git(error)
        }
    }

    public var message: String {
        switch self {
        case let .notARepository(folder): "\(folder) is not a Git repository."
        case .bareRepository: "A bare repository has no working tree, so it cannot be checkpointed here."
        case .unbornHead: "Make a first commit before creating a checkpoint."
        case let .operationInProgress(name):
            "A \(name) is in progress. Finish or abort it before creating a checkpoint."
        case let .identityMissing(gitMessage):
            gitMessage.trimmingCharacters(in: .whitespacesAndNewlines)
                + "\nGit needs your name and email to create a checkpoint. Set them with: "
                + "git config user.name \"Your Name\" and git config user.email \"you@example.com\" "
                + "(add --global to use them in every repository)."
        case .nameTaken: "Could not find a free checkpoint name. Try again in a moment."
        case let .git(error): error.message
        case .unexpectedOutput: "Git returned unexpected output."
        }
    }

    public var errorDescription: String? { message }

    public static func isIdentityProblem(_ gitMessage: String) -> Bool {
        let text = gitMessage.lowercased()
        return ["tell me who you are", "empty ident", "unable to auto-detect", "auto-detection is disabled"]
            .contains { text.contains($0) }
    }
}
