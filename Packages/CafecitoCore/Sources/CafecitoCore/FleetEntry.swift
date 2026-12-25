import Foundation

public struct DirtyCounts: Equatable, Sendable {
    public let staged: Int
    public let unstaged: Int
    public let untracked: Int
    public let conflicted: Int
    public let changed: Int

    public var isClean: Bool { changed == 0 }

    public init(staged: Int = 0, unstaged: Int = 0, untracked: Int = 0, conflicted: Int = 0, changed: Int = 0) {
        self.staged = staged
        self.unstaged = unstaged
        self.untracked = untracked
        self.conflicted = conflicted
        self.changed = changed
    }

    public init(entries: [StatusEntry]) {
        let visible = entries.filter { !$0.isIgnored }
        self.init(
            staged: visible.count { $0.isStaged },
            unstaged: visible.count { $0.isUnstaged },
            untracked: visible.count { $0.isUntracked },
            conflicted: visible.count { $0.isConflicted },
            changed: visible.count,
        )
    }
}

public struct Tracking: Equatable, Sendable {
    public let ahead: Int
    public let behind: Int

    public init(ahead: Int, behind: Int) {
        self.ahead = ahead
        self.behind = behind
    }
}

public struct LastCommit: Equatable, Sendable {
    public let shortHash: String
    public let subject: String
    public let date: Date

    public init(shortHash: String, subject: String, date: Date) {
        self.shortHash = shortHash
        self.subject = subject
        self.date = date
    }
}

public struct FleetTab: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let title: String
    public let directory: String
    public let agent: AgentCard.State?

    public init(id: UUID, title: String, directory: String, agent: AgentCard.State? = nil) {
        self.id = id
        self.title = title
        self.directory = directory
        self.agent = agent
    }
}

public enum FleetLoadState: Equatable, Sendable {
    case loading
    case loaded
    case missing
    case failed(String)
}

public struct FleetEntry: Equatable, Sendable, Identifiable {
    public let worktree: Worktree
    public var displayName: String
    public var isMain: Bool
    public var isCurrent: Bool
    public var tabs: [FleetTab]
    public var state: FleetLoadState
    public var dirty: DirtyCounts?
    public var tracking: Tracking?
    public var lastCommit: LastCommit?

    public var id: String { worktree.path }
    public var path: String { worktree.path }

    public var headLabel: String {
        switch worktree.head {
        case let .branch(name): name
        case .detached: "detached at \(worktree.commit.map { String($0.prefix(7)) } ?? "unknown commit")"
        case .bare: "bare"
        }
    }

    public init(
        worktree: Worktree,
        displayName: String,
        isMain: Bool = false,
        isCurrent: Bool = false,
        tabs: [FleetTab] = [],
        state: FleetLoadState = .loading,
        dirty: DirtyCounts? = nil,
        tracking: Tracking? = nil,
        lastCommit: LastCommit? = nil,
    ) {
        self.worktree = worktree
        self.displayName = displayName
        self.isMain = isMain
        self.isCurrent = isCurrent
        self.tabs = tabs
        self.state = state
        self.dirty = dirty
        self.tracking = tracking
        self.lastCommit = lastCommit
    }
}

public enum FleetUpdate: Equatable, Sendable {
    case listed(entries: [FleetEntry], hiddenCount: Int)
    case entry(FleetEntry)
    case listFailed(message: String)
}
