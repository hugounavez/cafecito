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

public struct FileDiff: Equatable, Sendable {
    public let oldPath: String?
    public let newPath: String?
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
    ) {
        self.oldPath = oldPath
        self.newPath = newPath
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
