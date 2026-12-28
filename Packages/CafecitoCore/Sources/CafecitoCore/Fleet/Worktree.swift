import Foundation

public struct Worktree: Equatable, Sendable, Identifiable {
    public enum Head: Equatable, Sendable {
        case branch(String)
        case detached
        case bare
    }

    public let path: String
    public let head: Head
    public let commit: String?
    public let isLocked: Bool
    public let lockReason: String?
    public let isPrunable: Bool
    public let pruneReason: String?

    public var id: String { path }
    public var folderName: String { URL(filePath: path).lastPathComponent }

    public init(
        path: String,
        head: Head,
        commit: String? = nil,
        isLocked: Bool = false,
        lockReason: String? = nil,
        isPrunable: Bool = false,
        pruneReason: String? = nil,
    ) {
        self.path = path
        self.head = head
        self.commit = commit
        self.isLocked = isLocked
        self.lockReason = lockReason
        self.isPrunable = isPrunable
        self.pruneReason = pruneReason
    }

    public static func parse(porcelain: String) -> [Worktree] {
        var worktrees: [Worktree] = []
        var record: [Substring] = []
        for line in porcelain.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.allSatisfy(\.isWhitespace) {
                if let worktree = parse(record: record) { worktrees.append(worktree) }
                record.removeAll()
            } else {
                record.append(line)
            }
        }
        if let worktree = parse(record: record) { worktrees.append(worktree) }
        return worktrees
    }

    private static func parse(record: [Substring]) -> Worktree? {
        var path: String?
        var head: Head = .detached
        var commit: String?
        var isLocked = false
        var lockReason: String?
        var isPrunable = false
        var pruneReason: String?

        for line in record {
            let fields = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
            let value = fields.count == 2 ? String(fields[1]) : nil
            switch fields.first {
            case "worktree": path = value
            case "HEAD": commit = value
            case "branch":
                if let value {
                    let prefix = "refs/heads/"
                    head = .branch(value.hasPrefix(prefix) ? String(value.dropFirst(prefix.count)) : value)
                }
            case "detached": head = .detached
            case "bare": head = .bare
            case "locked":
                isLocked = true
                lockReason = value
            case "prunable":
                isPrunable = true
                pruneReason = value
            default: break
            }
        }
        guard let path, !path.isEmpty else { return nil }
        return Worktree(
            path: path,
            head: head,
            commit: commit,
            isLocked: isLocked,
            lockReason: lockReason,
            isPrunable: isPrunable,
            pruneReason: pruneReason,
        )
    }
}
