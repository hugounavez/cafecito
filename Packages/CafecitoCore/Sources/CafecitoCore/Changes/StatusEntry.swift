public enum StatusCode: Equatable, Sendable, RawRepresentable {
    case unmodified
    case modified
    case typeChanged
    case added
    case deleted
    case renamed
    case copied
    case unmerged
    case untracked
    case ignored
    case unknown(Character)

    public init(rawValue: Character) {
        switch rawValue {
        case " ": self = .unmodified
        case "M": self = .modified
        case "T": self = .typeChanged
        case "A": self = .added
        case "D": self = .deleted
        case "R": self = .renamed
        case "C": self = .copied
        case "U": self = .unmerged
        case "?": self = .untracked
        case "!": self = .ignored
        default: self = .unknown(rawValue)
        }
    }

    public var rawValue: Character {
        switch self {
        case .unmodified: " "
        case .modified: "M"
        case .typeChanged: "T"
        case .added: "A"
        case .deleted: "D"
        case .renamed: "R"
        case .copied: "C"
        case .unmerged: "U"
        case .untracked: "?"
        case .ignored: "!"
        case let .unknown(character): character
        }
    }
}

public struct StatusEntry: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case ordinary, renamedOrCopied, untracked, ignored, conflicted
    }

    public let gitPath: GitPath
    public let originalGitPath: GitPath?
    public var path: String { gitPath.display }
    public var originalPath: String? { originalGitPath?.display }
    public let index: StatusCode
    public let worktree: StatusCode

    public var isConflicted: Bool {
        switch (index, worktree) {
        case (.unmerged, .unmerged), (.added, .added), (.deleted, .deleted),
             (.added, .unmerged), (.unmerged, .added),
             (.deleted, .unmerged), (.unmerged, .deleted):
            true
        default: false
        }
    }

    public var isUntracked: Bool { index == .untracked && worktree == .untracked }
    public var isIgnored: Bool { index == .ignored && worktree == .ignored }
    public var isStaged: Bool {
        !isConflicted && index != .unmodified && index != .untracked && index != .ignored
    }

    public var isUnstaged: Bool {
        !isConflicted && !isUntracked && !isIgnored &&
            worktree != .unmodified && worktree != .untracked && worktree != .ignored
    }

    public var kind: Kind {
        if isConflicted { return .conflicted }
        if isUntracked { return .untracked }
        if isIgnored { return .ignored }
        if index == .renamed || index == .copied || worktree == .renamed || worktree == .copied {
            return .renamedOrCopied
        }
        return .ordinary
    }

    public init(
        path: String,
        originalPath: String?,
        index: StatusCode,
        worktree: StatusCode,
    ) {
        self.init(
            gitPath: GitPath(path),
            originalGitPath: originalPath.map(GitPath.init),
            index: index,
            worktree: worktree,
        )
    }

    public init(
        gitPath: GitPath,
        originalGitPath: GitPath?,
        index: StatusCode,
        worktree: StatusCode,
    ) {
        self.gitPath = gitPath
        self.originalGitPath = originalGitPath
        self.index = index
        self.worktree = worktree
    }
}

public enum StatusWarning: Equatable, Sendable {
    case malformedRecord(String)
    case missingOriginalPath(path: String)
}

public struct StatusParseResult: Equatable, Sendable {
    public let entries: [StatusEntry]
    public let warnings: [StatusWarning]

    public init(
        entries: [StatusEntry],
        warnings: [StatusWarning],
    ) {
        self.entries = entries
        self.warnings = warnings
    }
}
