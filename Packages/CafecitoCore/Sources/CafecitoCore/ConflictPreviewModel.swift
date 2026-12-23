public struct ConflictPreviewModel: Equatable, Sendable {
    public enum PaneID: Hashable, Sendable {
        case ours, theirs, base, workingTree
    }

    public struct Line: Identifiable, Equatable, Sendable {
        public let id: Int
        public let number: Int
        public let text: String
        public let isChanged: Bool
        public var marker: String { isChanged ? "+" : " " }
        public let accessibilityLabel: String
    }

    public enum Body: Equatable, Sendable {
        case lines([Line])
        case message(String)
    }

    public struct Pane: Identifiable, Equatable, Sendable {
        public let id: PaneID
        public let title: String
        public let accessibilityLabel: String
        public let body: Body
        public let notes: [String]
        public let hiddenLineCount: Int
        public var hiddenNote: String? { hiddenLineCount > 0 ? "\(hiddenLineCount) more lines not shown" : nil }
    }

    public static let readOnlyHint = "Read-only preview. Resolve this conflict in your editor or terminal, then run `git status` to see what is left."

    public let path: String
    public let kindTitle: String
    public let operationTitle: String
    public let operationDetail: String?
    public let modeNote: String?
    public let panes: [Pane]
    public var defaultPane: PaneID { .ours }

    public init(versions: ConflictVersions, lineLimit: Int = 5000, diffCellLimit: Int = LineDiff.defaultCellLimit) {
        path = versions.path.display
        kindTitle = Self.title(for: versions.kind)
        let head = versions.sides.head ?? "the current branch"
        (operationTitle, operationDetail) = Self.operationText(versions.sides, head: head)
        modeNote = versions.modesDiffer
            ? "File mode differs: base \(versions.base.mode ?? "none"), ours \(versions.ours.mode ?? "none"), theirs \(versions.theirs.mode ?? "none")."
            : nil

        let fileName = versions.path.display.split(separator: "/").last.map(String.init) ?? versions.path.display
        let baseLines = Self.lines(of: versions.base.content)
        let builder = PaneBuilder(fileName: fileName, lineLimit: lineLimit, diffCellLimit: diffCellLimit,
                                  baseLines: baseLines, modesDiffer: versions.modesDiffer,
                                  baseIsAbsent: versions.base.content == .absent)
        var panes = [
            builder.pane(.ours, title: "Ours (\(versions.sides.ours))", spoken: "Ours", version: versions.ours,
                         absentMessage: Self.absentSideMessage(baseIsAbsent: versions.base.content == .absent), compareToBase: true),
            builder.pane(.theirs, title: "Theirs (\(versions.sides.theirs))", spoken: "Theirs", version: versions.theirs,
                         absentMessage: Self.absentSideMessage(baseIsAbsent: versions.base.content == .absent), compareToBase: true),
            builder.pane(.base, title: "Base", spoken: "Base", version: versions.base,
                         absentMessage: "Not present in the common ancestor.", compareToBase: false),
        ]
        if versions.workingTree != .absent {
            panes.append(builder.pane(.workingTree, title: "Working tree (with markers)", spoken: "Working tree with conflict markers",
                                      version: ConflictVersion(mode: nil, objectID: nil, content: versions.workingTree),
                                      absentMessage: "", compareToBase: false))
        }
        self.panes = panes
    }

    public func pane(_ id: PaneID) -> Pane? {
        panes.first { $0.id == id }
    }

    static func title(for kind: ConflictKind) -> String {
        switch kind {
        case .bothModified: "Both modified"
        case .bothAdded: "Both added"
        case .bothDeleted: "Both deleted"
        case .addedByUs: "Added by us"
        case .addedByThem: "Added by them"
        case .deletedByUs: "Deleted by us, modified by them"
        case .deletedByThem: "Modified by us, deleted by them"
        }
    }

    private static func operationText(_ sides: ConflictSides, head: String) -> (String, String?) {
        let plain = "Ours is what is checked out now. Theirs is what is being brought in."
        switch sides.operation {
        case .merge(let incoming):
            return (incoming.map { "Merging \($0) into \(head)" } ?? "Merging into \(head)", plain)
        case .rebase(let onto, let branch):
            let title = branch.map { "Rebasing \($0) onto \(onto)" } ?? "Rebasing: your commit onto \(onto)"
            return (title, "While rebasing, Git replays your commit on top of \(onto), so the sides are swapped: "
                + "Ours is \(onto), the branch you are rebasing onto, and Theirs is your own commit being replayed.")
        case .cherryPick(let commit):
            return ("Cherry-picking \(commit) onto \(head)", plain)
        case .revert(let commit):
            return ("Reverting \(commit) on \(head)", plain)
        case .stash:
            return ("Applying a stash", plain)
        case .unknown:
            return ("The operation in progress was not detected", nil)
        }
    }

    private static func absentSideMessage(baseIsAbsent: Bool) -> String {
        baseIsAbsent ? "This side does not have this file." : "This side deleted the file."
    }

    static func lines(of content: ConflictContent) -> [String]? {
        guard case .text(let text, _) = content else { return nil }
        return splitLines(text)
    }

    static func splitLines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { slice -> String in
            var scalars = slice
            if scalars.last == "\r" { scalars = scalars.dropLast() }
            return String(String.UnicodeScalarView(scalars))
        }
        if text.unicodeScalars.last == "\n", lines.last == "" { lines.removeLast() }
        return lines
    }

    public static func sizeText(_ bytes: Int) -> String {
        if bytes < 1024 { return bytes == 1 ? "1 byte" : "\(bytes) bytes" }
        let units = ["KB", "MB", "GB"]
        var value = Double(bytes) / 1024
        var unit = 0
        while value >= 1024, unit < units.count - 1 {
            value /= 1024
            unit += 1
        }
        let rounded = (value * 10).rounded() / 10
        return "\(rounded) \(units[unit])"
    }
}

private struct PaneBuilder {
    let fileName: String
    let lineLimit: Int
    let diffCellLimit: Int
    let baseLines: [String]?
    let modesDiffer: Bool
    let baseIsAbsent: Bool

    func pane(_ id: ConflictPreviewModel.PaneID, title: String, spoken: String, version: ConflictVersion,
              absentMessage: String, compareToBase: Bool) -> ConflictPreviewModel.Pane {
        var notes: [String] = []
        if modesDiffer, let mode = version.mode { notes.append("Mode \(mode)\(version.isExecutable ? " (executable)" : "")") }
        let body: ConflictPreviewModel.Body
        var hidden = 0
        var summary: String

        switch version.content {
        case .absent:
            body = .message(absentMessage)
            summary = absentMessage
        case .binary(let size):
            body = .message("Binary file (\(ConflictPreviewModel.sizeText(size)))")
            summary = "binary file"
        case .tooLarge(let size):
            body = .message("Too large to preview (\(ConflictPreviewModel.sizeText(size)))")
            summary = "too large to preview"
        case .symlink(let target):
            body = .message("Symbolic link to \(target)")
            summary = "symbolic link"
        case .submodule(let objectID):
            body = .message("Submodule at \(objectID)")
            summary = "submodule"
        case .unreadable(let reason):
            body = .message("Could not read this version: \(reason)")
            summary = "could not be read"
        case .text(let text, let flags):
            let all = ConflictPreviewModel.splitLines(text)
            if flags.isLossy { notes.append("Some bytes were not valid UTF-8 and were shown as replacement characters.") }
            if flags.usesCRLF { notes.append("Uses Windows line endings (CRLF).") }
            if !all.isEmpty, !flags.endsWithNewline { notes.append("No newline at end of file.") }
            var changed = Set<Int>()
            if compareToBase {
                if let baseLines {
                    if let diff = LineDiff.compare(old: baseLines, new: all, cellLimit: diffCellLimit) {
                        changed = diff.addedIndices
                        notes.append("+ marks \(diff.addedIndices.count) lines not in the common ancestor; \(diff.removedCount) ancestor lines are not here.")
                    } else {
                        notes.append("Line comparison with the common ancestor was skipped because the files are too large.")
                    }
                } else if baseIsAbsent {
                    notes.append("There is no common ancestor, so no lines are marked.")
                } else {
                    notes.append("No line comparison: the common ancestor is not a text file.")
                }
            }
            if all.isEmpty {
                body = .message("Empty file")
                summary = "empty file"
            } else {
                let shown = all.prefix(lineLimit)
                hidden = all.count - shown.count
                body = .lines(shown.enumerated().map { index, line in
                    let display = line.count > 2000 ? String(line.prefix(2000)) + "… (line truncated)" : line
                    let isChanged = changed.contains(index)
                    let spokenText = display.isEmpty ? "blank" : display
                    let label = isChanged
                        ? "Line \(index + 1), not in the common ancestor: \(spokenText)"
                        : "Line \(index + 1): \(spokenText)"
                    return .init(id: index, number: index + 1, text: display, isChanged: isChanged, accessibilityLabel: label)
                })
                summary = all.count == 1 ? "1 line" : "\(all.count) lines"
            }
        }
        return .init(id: id, title: title, accessibilityLabel: "\(spoken), \(fileName), \(summary)",
                     body: body, notes: notes, hiddenLineCount: hidden)
    }
}
