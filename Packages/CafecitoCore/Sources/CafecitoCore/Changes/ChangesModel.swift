public enum ChangeSection: String, CaseIterable, Sendable {
    case conflicts, staged, unstaged, untracked

    public var title: String {
        switch self {
        case .conflicts: "Conflicts"
        case .staged: "Staged"
        case .unstaged: "Unstaged"
        case .untracked: "Untracked"
        }
    }

    fileprivate var accessibilityName: String {
        self == .conflicts ? "conflict" : rawValue
    }
}

public struct ChangeRowID: Hashable, Sendable {
    public let section: ChangeSection
    public let gitPath: GitPath

    public init(section: ChangeSection, gitPath: GitPath) {
        self.section = section
        self.gitPath = gitPath
    }
}

public struct ChangeRow: Identifiable, Equatable, Sendable {
    public enum ChangeKind: CaseIterable, Sendable {
        case added, modified, deleted, renamed, copied, typeChanged, conflicted, untracked

        public var label: String {
            switch self {
            case .added: "Added"
            case .modified: "Modified"
            case .deleted: "Deleted"
            case .renamed: "Renamed"
            case .copied: "Copied"
            case .typeChanged: "Type changed"
            case .conflicted: "Conflicted"
            case .untracked: "Untracked"
            }
        }

        public var symbolName: String {
            switch self {
            case .added: "plus.circle"
            case .modified: "pencil"
            case .deleted: "minus.circle"
            case .renamed: "arrow.right.circle"
            case .copied: "doc.on.doc"
            case .typeChanged: "arrow.triangle.2.circlepath"
            case .conflicted: "exclamationmark.triangle"
            case .untracked: "questionmark.circle"
            }
        }

        fileprivate init(code: StatusCode) {
            switch code {
            case .added: self = .added
            case .deleted: self = .deleted
            case .renamed: self = .renamed
            case .copied: self = .copied
            case .typeChanged: self = .typeChanged
            default: self = .modified
            }
        }
    }

    public let section: ChangeSection
    public let kind: ChangeKind
    public let conflictKind: ConflictKind?
    public let gitPath: GitPath
    public let originalGitPath: GitPath?
    public let displayPath: String
    private let spokenPath: String

    public var id: ChangeRowID { ChangeRowID(section: section, gitPath: gitPath) }
    public var accessibilityLabel: String { "\(kind.label), \(spokenPath), \(section.accessibilityName)" }

    fileprivate init(section: ChangeSection, kind: ChangeKind, entry: StatusEntry) {
        self.section = section
        self.kind = kind
        conflictKind = section == .conflicts ? ConflictKind(entry: entry) : nil
        gitPath = entry.gitPath
        originalGitPath = kind == .renamed || kind == .copied ? entry.originalGitPath : nil
        if let original = entry.originalPath, kind == .renamed || kind == .copied {
            displayPath = "\(original) -> \(entry.path)"
            spokenPath = "\(original) to \(entry.path)"
        } else {
            displayPath = entry.path
            spokenPath = entry.path
        }
    }
}

public struct ChangesSectionContent: Equatable, Sendable {
    public let section: ChangeSection
    public let rows: [ChangeRow]
    public let totalCount: Int
    public var hiddenCount: Int { totalCount - rows.count }
}

public struct ChangesModel: Equatable, Sendable {
    public let sections: [ChangesSectionContent]
    public let warningCount: Int
    public var totalCount: Int { sections.reduce(0) { $0 + $1.totalCount } }
    public var hiddenCount: Int { sections.reduce(0) { $0 + $1.hiddenCount } }
    public var isEmpty: Bool { totalCount == 0 }
    public var hiddenNote: String? { hiddenCount > 0 ? "\(hiddenCount) more not shown" : nil }
    public var warningNote: String? {
        guard warningCount > 0 else { return nil }
        return warningCount == 1 ? "1 entry could not be read" : "\(warningCount) entries could not be read"
    }

    public func row(for id: ChangeRowID) -> ChangeRow? {
        sections.first { $0.section == id.section }?.rows.first { $0.id == id }
    }

    public var summary: String {
        var text = "No changes"
        if !isEmpty {
            let counts = ChangeSection.allCases.map { section in
                let count = sections.first { $0.section == section }?.totalCount ?? 0
                let name = section == .conflicts && count != 1 ? "conflicts" : section.accessibilityName
                return "\(count) \(name)"
            }
            text = "\(totalCount) \(totalCount == 1 ? "change" : "changes"): " + counts.joined(separator: ", ")
        }
        return ([text] + [hiddenNote, warningNote].compactMap(\.self)).joined(separator: ". ")
    }

    public init(entries: [StatusEntry], rowLimit: Int = 2000, warningCount: Int = 0) {
        self.warningCount = warningCount
        var grouped: [ChangeSection: [ChangeRow]] = [:]

        for entry in entries {
            if entry.isConflicted {
                grouped[.conflicts, default: []].append(ChangeRow(section: .conflicts, kind: .conflicted, entry: entry))
            } else if entry.isUntracked {
                grouped[.untracked, default: []].append(ChangeRow(section: .untracked, kind: .untracked, entry: entry))
            } else if !entry.isIgnored {
                if entry.isStaged {
                    grouped[.staged, default: []].append(ChangeRow(section: .staged, kind: ChangeRow.ChangeKind(code: entry.index), entry: entry))
                }
                if entry.isUnstaged {
                    grouped[.unstaged, default: []].append(ChangeRow(section: .unstaged, kind: ChangeRow.ChangeKind(code: entry.worktree), entry: entry))
                }
            }
        }

        var remaining = max(0, rowLimit)
        var contents: [ChangesSectionContent] = []
        for section in ChangeSection.allCases {
            guard let rows = grouped[section], !rows.isEmpty else { continue }
            let sorted = rows.sorted {
                if $0.displayPath != $1.displayPath { return $0.displayPath < $1.displayPath }
                return $0.gitPath.bytes.lexicographicallyPrecedes($1.gitPath.bytes)
            }
            let visible = Array(sorted.prefix(remaining))
            contents.append(ChangesSectionContent(section: section, rows: visible, totalCount: rows.count))
            remaining -= visible.count
        }
        sections = contents
    }
}
