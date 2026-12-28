public enum ChangeKind: Equatable, Sendable {
    case modified, added, deleted
    case renamed(similarity: Int)
    case copied(similarity: Int)
    case modeChangeOnly
}

public struct DiffLine: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case context, added, removed, noNewlineMarker
    }

    public let kind: Kind
    public let text: String
    public let oldLineNumber: Int?
    public let newLineNumber: Int?

    public init(
        kind: Kind,
        text: String,
        oldLineNumber: Int?,
        newLineNumber: Int?,
    ) {
        self.kind = kind
        self.text = text
        self.oldLineNumber = oldLineNumber
        self.newLineNumber = newLineNumber
    }
}

public struct DiffHunk: Equatable, Sendable {
    public let header: String
    public let oldStart: Int
    public let oldCount: Int
    public let newStart: Int
    public let newCount: Int
    public let sectionHeading: String?
    public let lines: [DiffLine]

    public var addedCount: Int { lines.filter { $0.kind == .added }.count }
    public var removedCount: Int { lines.filter { $0.kind == .removed }.count }

    public init(
        header: String,
        oldStart: Int,
        oldCount: Int,
        newStart: Int,
        newCount: Int,
        sectionHeading: String?,
        lines: [DiffLine],
    ) {
        self.header = header
        self.oldStart = oldStart
        self.oldCount = oldCount
        self.newStart = newStart
        self.newCount = newCount
        self.sectionHeading = sectionHeading
        self.lines = lines
    }
}

public struct BinarySizes: Equatable, Sendable {
    public let old: Int?
    public let new: Int?

    public init(old: Int?, new: Int?) {
        self.old = old
        self.new = new
    }
}

public enum FileType: Equatable, Sendable {
    case regular, symlink, submodule
}

public struct FileDiff: Equatable, Sendable {
    public let oldGitPath: GitPath?
    public let newGitPath: GitPath?
    public var oldPath: String? { oldGitPath?.display }
    public var newPath: String? { newGitPath?.display }
    public var gitPath: GitPath? { newGitPath ?? oldGitPath }
    public let isBinary: Bool
    public let binarySizes: BinarySizes?
    public let fileType: FileType
    public let kind: ChangeKind
    public let oldMode: String?
    public let newMode: String?
    public let hunks: [DiffHunk]

    public var path: String { newPath ?? oldPath ?? "" }
    public var addedCount: Int { hunks.reduce(0) { $0 + $1.addedCount } }
    public var removedCount: Int { hunks.reduce(0) { $0 + $1.removedCount } }

    public init(
        oldPath: String?,
        newPath: String?,
        kind: ChangeKind,
        oldMode: String?,
        newMode: String?,
        hunks: [DiffHunk],
        isBinary: Bool = false,
        binarySizes: BinarySizes? = nil,
        fileType: FileType = .regular,
    ) {
        self.init(
            oldGitPath: oldPath.map(GitPath.init),
            newGitPath: newPath.map(GitPath.init),
            kind: kind,
            oldMode: oldMode,
            newMode: newMode,
            hunks: hunks,
            isBinary: isBinary,
            binarySizes: binarySizes,
            fileType: fileType,
        )
    }

    public init(
        oldGitPath: GitPath?,
        newGitPath: GitPath?,
        kind: ChangeKind,
        oldMode: String?,
        newMode: String?,
        hunks: [DiffHunk],
        isBinary: Bool = false,
        binarySizes: BinarySizes? = nil,
        fileType: FileType = .regular,
    ) {
        self.oldGitPath = oldGitPath
        self.newGitPath = newGitPath
        self.isBinary = isBinary
        self.binarySizes = binarySizes
        self.fileType = fileType
        self.kind = kind
        self.oldMode = oldMode
        self.newMode = newMode
        self.hunks = hunks
    }
}

public enum DiffWarning: Equatable, Sendable {
    case truncatedHunk(path: String, header: String)
    case malformedHunkHeader(String)
    case unexpectedLine(String)
    case unresolvedPaths(header: String)
    case skippedCombinedDiff(String)
}

public struct DiffParseResult: Equatable, Sendable {
    public let files: [FileDiff]
    public let warnings: [DiffWarning]

    public init(
        files: [FileDiff],
        warnings: [DiffWarning],
    ) {
        self.files = files
        self.warnings = warnings
    }
}
