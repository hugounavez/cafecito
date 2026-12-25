public struct GitWriteFailure: Error, Equatable, Sendable {
    public let message: String
    public let failedPaths: [String]
    public let isIndexLocked: Bool
    private let completedCommands: Int
    private let totalCommands: Int

    public init(error: GitError, command: GitWriteCommand?, completedCommands: Int, totalCommands: Int, preserveStandardError: Bool = false) {
        isIndexLocked = error.message.contains("index.lock")
        if preserveStandardError, case .failed(_, let stderr) = error, !stderr.isEmpty {
            message = stderr
        } else {
            message = isIndexLocked
                ? "Another Git process is using this repository (index.lock exists). Wait for it to finish and try again. If no Git process is running, delete the stale .git/index.lock file."
                : error.message
        }
        failedPaths = command?.paths.map(\.display) ?? []
        self.completedCommands = completedCommands
        self.totalCommands = totalCommands
    }

    private init(unreadablePaths: [GitPath]) {
        message = "Git cannot be given paths that are not valid UTF-8; nothing was changed."
        failedPaths = unreadablePaths.map(\.display)
        isIndexLocked = false
        completedCommands = 0
        totalCommands = 0
    }

    private init(message: String) {
        self.message = message
        failedPaths = []
        isIndexLocked = false
        completedCommands = 0
        totalCommands = 0
    }

    public static let conflictsPresent = GitWriteFailure(
        message: "Stage All and Unstage All are unavailable while there are conflicts: resolve them first.",
    )

    public static func unreadable(paths: [GitPath]) -> GitWriteFailure {
        GitWriteFailure(unreadablePaths: paths)
    }

    public static func report(_ text: String) -> GitWriteFailure {
        GitWriteFailure(message: text)
    }

    public var summary: String {
        var summary = message
        if !failedPaths.isEmpty {
            summary += "\nFailed on: " + failedPaths.prefix(3).joined(separator: ", ")
            if failedPaths.count > 3 {
                summary += " and \(failedPaths.count - 3) more"
            }
        }
        if completedCommands > 0 {
            summary += "\n\(completedCommands) of \(totalCommands) steps had finished before this one failed; later steps did not run."
        }
        return summary
    }
}
