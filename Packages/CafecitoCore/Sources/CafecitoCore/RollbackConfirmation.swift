public struct RollbackConfirmation: Equatable, Sendable {
    public let title: String
    public let message: String
    public let confirmTitle = "Roll Back"
    public let cancelTitle = "Cancel"

    public init(plan: RollbackPlan) {
        let commits = "\(plan.commitsToRemove) \(plan.commitsToRemove == 1 ? "commit" : "commits")"
        title = "Roll back \(plan.branch) to \"\(plan.checkpointLabel)\" (\(plan.shortCheckpoint))?"
        var lines = [
            "\(commits) will be removed from \(plan.branch). They stay reachable from the tag \(plan.safetyTagName).",
            "Your working tree is clean, so no uncommitted work is affected.",
        ]
        if !plan.subjects.isEmpty {
            lines.append("Undone:")
            lines += plan.subjects.map { "- " + $0 }
            if plan.commitsToRemove > plan.subjects.count {
                lines.append("and \(plan.commitsToRemove - plan.subjects.count) more")
            }
        }
        message = lines.joined(separator: "\n")
    }

    public static func success(_ plan: RollbackPlan) -> String {
        "Rolled back \(plan.branch) to \"\(plan.checkpointLabel)\" (\(plan.shortCheckpoint)). "
            + "\(plan.commitsToRemove) \(plan.commitsToRemove == 1 ? "commit is" : "commits are") still reachable from the tag \(plan.safetyTagName)."
    }
}

public enum ResetAftermath: Equatable, Sendable {
    case untouched, headKeptFilesChanged, unknown
}

public enum RollbackError: Error, Equatable, Sendable {
    case refused(RollbackRefusal)
    case stale
    case git(String)
    case safetyTagFailed(tag: String, message: String)
    case resetFailed(message: String, aftermath: ResetAftermath, tag: String)
    case notVerified(actual: String, tag: String)

    public var message: String {
        switch self {
        case let .refused(refusal): refusal.message
        case .stale: "The repository changed since the confirmation was prepared. Nothing was changed; review and try again."
        case let .git(message): message
        case let .safetyTagFailed(tag, message):
            "Rollback cancelled: could not create the safety tag \(tag). \(message) Nothing was changed."
        case let .resetFailed(message, aftermath, tag):
            "Rollback failed: \(message) " + Self.describe(aftermath, tag: tag)
        case let .notVerified(actual, tag):
            "Git reported success but HEAD is \(actual), not the checkpoint. The old position is saved as the tag \(tag)."
        }
    }

    private static func describe(_ aftermath: ResetAftermath, tag: String) -> String {
        switch aftermath {
        case .untouched: "Nothing was changed (HEAD and the working tree are as they were). The safety tag \(tag) exists and can be ignored."
        case .headKeptFilesChanged:
            "HEAD did not move, but Git changed some files before failing. Your commits are intact; "
                + "run git status and review the changes before doing anything else. The safety tag \(tag) exists."
        case .unknown: "The state could not be confirmed; check git status and git log. The old position is saved as the tag \(tag)."
        }
    }
}
