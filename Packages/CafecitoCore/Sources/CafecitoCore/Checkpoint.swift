import Foundation

public struct Checkpoint: Identifiable, Equatable, Sendable {
    public enum Origin: Equatable, Sendable {
        case cafecito
        case foreign(note: String)
    }

    public let refName: String
    public let label: String
    public let createdAt: Date
    public let commit: String
    public let branch: String?
    public let origin: Origin
    public var isAncestorOfHead: Bool
    public var commitsAhead: Int?

    public var id: String { refName }
    public var shortCommit: String { String(commit.prefix(7)) }

    public init(
        refName: String,
        label: String,
        createdAt: Date,
        commit: String,
        branch: String?,
        origin: Origin,
        isAncestorOfHead: Bool = false,
        commitsAhead: Int? = nil,
    ) {
        self.refName = refName
        self.label = label
        self.createdAt = createdAt
        self.commit = commit
        self.branch = branch
        self.origin = origin
        self.isAncestorOfHead = isAncestorOfHead
        self.commitsAhead = commitsAhead
    }

    public var note: String? {
        if case let .foreign(note) = origin { note } else { nil }
    }

    public var branchText: String {
        switch origin {
        case .cafecito: branch.map { "on \($0)" } ?? "on a detached HEAD"
        case .foreign: "branch unknown"
        }
    }

    public var reachText: String {
        guard isAncestorOfHead else { return "Not in the current history" }
        guard let commitsAhead else { return "In the current history" }
        return switch commitsAhead {
        case 0: "At the current commit"
        case 1: "1 commit behind HEAD"
        default: "\(commitsAhead) commits behind HEAD"
        }
    }

    public var accessibilityLabel: String {
        var parts = [label, createdAt.formatted(date: .abbreviated, time: .shortened), shortCommit, branchText, reachText]
        if let note { parts.append(note) }
        return parts.joined(separator: ", ")
    }
}

public struct CheckpointList: Equatable, Sendable {
    public static let limit = 200
    public static let reachLimit = 20

    public let checkpoints: [Checkpoint]
    public let hasMore: Bool
    public let skippedCount: Int

    public init(checkpoints: [Checkpoint], hasMore: Bool, skippedCount: Int) {
        self.checkpoints = checkpoints
        self.hasMore = hasMore
        self.skippedCount = skippedCount
    }

    public var note: String? {
        var parts: [String] = []
        if hasMore { parts.append("Showing the newest \(Self.limit) checkpoints.") }
        if skippedCount > 0 {
            parts.append("\(skippedCount) \(skippedCount == 1 ? "tag" : "tags") under the checkpoint prefix could not be read and \(skippedCount == 1 ? "is" : "are") not shown.")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

public enum CheckpointText {
    public static let scope = "Saves the current commit. Uncommitted changes are not saved."

    public static func dirtyNote(count: Int) -> String? {
        count > 0
            ? "You have \(count) uncommitted \(count == 1 ? "change" : "changes"); they are not part of this checkpoint."
            : nil
    }
}
