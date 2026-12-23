public struct DiffDisplayRow: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case hunkHeader, context, added, removed, noNewline
    }

    public let id: Int
    public let kind: Kind
    public let text: String
    public let oldNumber: Int?
    public let newNumber: Int?

    public let marker: String
    public let accessibilityLabel: String

    public init(id: Int, kind: Kind, text: String, oldNumber: Int?, newNumber: Int?) {
        self.id = id
        self.kind = kind
        self.text = text
        self.oldNumber = oldNumber
        self.newNumber = newNumber

        let spokenText = text.isEmpty ? "blank" : text
        switch kind {
        case .hunkHeader:
            marker = ""
            accessibilityLabel = "Hunk \(spokenText)"
        case .context:
            marker = " "
            accessibilityLabel = "Line \((newNumber ?? oldNumber).map(String.init) ?? ""): \(spokenText)"
        case .added:
            marker = "+"
            accessibilityLabel = "Added line \(newNumber.map(String.init) ?? ""): \(spokenText)"
        case .removed:
            marker = "-"
            accessibilityLabel = "Removed line \(oldNumber.map(String.init) ?? ""): \(spokenText)"
        case .noNewline:
            marker = ""
            accessibilityLabel = "No newline at end of file"
        }
    }

    fileprivate init(id: Int, line: DiffLine) {
        let kind: Kind = switch line.kind {
        case .context: .context
        case .added: .added
        case .removed: .removed
        case .noNewlineMarker: .noNewline
        }
        let text = line.text.count > 2000 ? String(line.text.prefix(2000)) + "… (line truncated)" : line.text
        self.init(id: id, kind: kind, text: text, oldNumber: line.oldLineNumber, newNumber: line.newLineNumber)
    }
}

public struct DiffViewModel: Equatable, Sendable {
    public enum Body: Equatable, Sendable {
        case rows([DiffDisplayRow]), binary(String), empty(String)
    }

    public let title: String
    public let kindLabel: String
    public let sectionLabel: String
    public let addedCount: Int
    public let removedCount: Int
    public let body: Body
    public let hiddenLineCount: Int
    public let warningNote: String?

    public var hiddenNote: String? {
        hiddenLineCount > 0 ? "\(hiddenLineCount) more lines not shown" : nil
    }

    public var summary: String {
        "\(kindLabel), \(sectionLabel), \(addedCount) added, \(removedCount) removed"
    }

    public init(row: ChangeRow, files: [FileDiff], warningCount: Int = 0, lineLimit: Int = 5000) {
        title = row.displayPath
        let file = files.first { $0.newGitPath == row.gitPath }
            ?? files.first { $0.oldGitPath == row.gitPath }
            ?? files.first { file in
                guard let original = row.originalGitPath else { return false }
                return file.oldGitPath == original || file.newGitPath == original
            }
            ?? files.first
        switch file?.kind {
        case .renamed(let similarity) where row.kind == .renamed,
             .copied(let similarity) where row.kind == .copied:
            kindLabel = "\(row.kind.label) (\(similarity)% similarity)"
        default:
            kindLabel = row.kind.label
        }
        sectionLabel = switch row.section {
        case .staged: "Staged changes"
        case .unstaged: "Unstaged changes"
        case .untracked: "Untracked file"
        case .conflicts: "Conflict"
        }
        if warningCount > 0 {
            warningNote = "Part of this diff could not be read"
        } else if files.count > 1 {
            warningNote = "Git reported more than one change for this path; showing the best match"
        } else {
            warningNote = nil
        }
        addedCount = file?.addedCount ?? 0
        removedCount = file?.removedCount ?? 0

        if let file, file.isBinary {
            body = .binary(row.section == .untracked ? "Binary or large file, not shown" : "Binary file, not shown")
            hiddenLineCount = 0
        } else if let file, !file.hunks.isEmpty {
            var rows: [DiffDisplayRow] = []
            let limit = max(0, lineLimit)
            var total = 0
            for hunk in file.hunks {
                total += 1 + hunk.lines.count
                guard rows.count < limit else { continue }
                rows.append(DiffDisplayRow(id: rows.count, kind: .hunkHeader, text: hunk.header, oldNumber: nil, newNumber: nil))
                for line in hunk.lines.prefix(limit - rows.count) {
                    rows.append(DiffDisplayRow(id: rows.count, line: line))
                }
            }
            body = .rows(rows)
            hiddenLineCount = total - rows.count
        } else {
            if row.section == .untracked {
                body = .empty("Empty file")
            } else if let file, file.kind == .modeChangeOnly, let oldMode = file.oldMode, let newMode = file.newMode {
                body = .empty("Mode changed from \(oldMode) to \(newMode)")
            } else {
                body = .empty("No differences")
            }
            hiddenLineCount = 0
        }
    }
}
