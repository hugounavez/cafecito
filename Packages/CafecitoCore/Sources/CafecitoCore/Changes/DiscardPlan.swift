public enum DiscardRefusal: Error, Equatable, Sendable {
    case empty
    case conflicted(GitPath)
    case stagedRow(GitPath)
    case mixedSections
    case intentToAdd(GitPath)
    case unsafePath(GitPath)
    case unreadablePath([GitPath])
    case tooManyRows(hidden: Int)
    case tooLargeToVerify(GitPath)
    case stale

    public var message: String {
        switch self {
        case .empty: "There are no changes to discard."
        case let .conflicted(path): "Resolve the conflict in \(path.display) first."
        case let .stagedRow(path): "\(path.display) is staged and cannot be discarded here."
        case .mixedSections: "Discard tracked changes and untracked items separately."
        case let .intentToAdd(path): "\(path.display) is marked for addition; unstage it first."
        case let .unsafePath(path): "Unsafe repository path: \(path.display)."
        case .unreadablePath: "Some paths are not valid UTF-8; nothing was changed."
        case let .tooManyRows(hidden): "\(hidden) changes are hidden. Please discard individually."
        case let .tooLargeToVerify(path): "\(path.display) is too large to verify before deleting; delete it manually"
        case .stale: "The repository changed, refresh and try again."
        }
    }
}

public struct DiscardSnapshot: Equatable, Sendable {
    public let repository: String
    public let entries: [GitPath: String]

    public init(repository: String, entries: [GitPath: String]) {
        self.repository = repository
        self.entries = entries
    }
}

public struct DiscardPlan: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case tracked, untracked
    }

    public let kind: Kind
    public let rows: [ChangeRow]
    public let alsoStaged: Set<GitPath>
    public let coversSection: ChangeSection?
    public let sectionCount: Int?
    public private(set) var snapshot: DiscardSnapshot?

    public func with(snapshot: DiscardSnapshot) -> DiscardPlan {
        var copy = self
        copy.snapshot = snapshot
        return copy
    }

    public static func make(rows: [ChangeRow], in model: ChangesModel) -> Result<Self, DiscardRefusal> {
        make(rows: rows, in: model, coversSection: nil, sectionCount: nil)
    }

    public static func section(_ section: ChangeSection, in model: ChangesModel) -> Result<Self, DiscardRefusal> {
        guard let content = model.sections.first(where: { $0.section == section }) else {
            return .failure(.empty)
        }
        guard content.hiddenCount == 0 else {
            return .failure(.tooManyRows(hidden: content.hiddenCount))
        }
        return make(rows: content.rows, in: model, coversSection: section, sectionCount: content.totalCount)
    }

    private static func make(
        rows: [ChangeRow], in model: ChangesModel, coversSection: ChangeSection?, sectionCount: Int?,
    ) -> Result<Self, DiscardRefusal> {
        var seen: Set<ChangeRowID> = []
        let rows = rows.filter { seen.insert($0.id).inserted }
        guard let first = rows.first else { return .failure(.empty) }
        for row in rows {
            if row.section == .conflicts { return .failure(.conflicted(row.gitPath)) }
            if row.section == .staged { return .failure(.stagedRow(row.gitPath)) }
            if row.section == .unstaged, row.kind == .added { return .failure(.intentToAdd(row.gitPath)) }
        }
        guard rows.allSatisfy({ $0.section == first.section }) else { return .failure(.mixedSections) }
        let unreadable = rows.map(\.gitPath).filter { !$0.isValidUTF8 }
        guard unreadable.isEmpty else { return .failure(.unreadablePath(unreadable)) }
        for row in rows {
            let path = row.gitPath
            let bytes = path.bytes.last == 47 && row.section == .untracked ? path.bytes.dropLast() : path.bytes[...]
            let components = bytes.split(separator: 47, omittingEmptySubsequences: false)
                .map { String(decoding: $0, as: UTF8.self) }
            guard !path.bytes.isEmpty, path.bytes.first != 47, !path.bytes.contains(0),
                  !components.contains(""), !components.contains("."), !components.contains(".."),
                  !components.contains(where: { $0.lowercased() == ".git" })
            else {
                return .failure(.unsafePath(path))
            }
        }
        let kind: Kind = first.section == .unstaged ? .tracked : .untracked
        let staged = Set(model.sections.filter { $0.section == .staged }.flatMap(\.rows).map(\.gitPath))
        return .success(Self(
            kind: kind, rows: rows, alsoStaged: kind == .tracked ? staged.intersection(rows.map(\.gitPath)) : [],
            coversSection: coversSection, sectionCount: sectionCount,
        ))
    }

    public func commands() -> [GitWriteCommand] {
        var seen: Set<GitPath> = []
        let paths = rows.map(\.gitPath).filter { seen.insert($0).inserted }
        func commands(_ paths: [GitPath], prefix: [String]) -> [GitWriteCommand] {
            stride(from: 0, to: paths.count, by: GitWriteRequest.chunkSize).map { start in
                let chunk = Array(paths[start ..< min(start + GitWriteRequest.chunkSize, paths.count)])
                return GitWriteCommand(arguments: prefix + chunk.map(\.display), paths: chunk)
            }
        }
        switch kind {
        case .tracked:
            return commands(paths, prefix: ["--literal-pathspecs", "restore", "--worktree", "--"])
        case .untracked:
            return commands(paths.filter { $0.bytes.last != 47 }, prefix: ["--literal-pathspecs", "clean", "-f", "--"])
                + commands(paths.filter { $0.bytes.last == 47 }, prefix: ["--literal-pathspecs", "clean", "-fd", "--"])
        }
    }

    public func verify(against fresh: ChangesModel) -> DiscardRefusal? {
        guard rows.allSatisfy({ fresh.row(for: $0.id)?.kind == $0.kind }) else { return .stale }
        if let coversSection {
            guard let content = fresh.sections.first(where: { $0.section == coversSection }),
                  content.totalCount == sectionCount, content.hiddenCount == 0,
                  Set(content.rows.map(\.id)) == Set(rows.map(\.id)) else { return .stale }
        }
        return nil
    }
}
