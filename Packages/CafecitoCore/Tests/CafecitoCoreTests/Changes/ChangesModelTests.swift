import CafecitoCore
import Testing

struct ChangesModelTests {
    @Test func `maps all kinds with distinct labels and symbols`() {
        let model = ChangesModel(entries: StatusParser.parse("A  added\0 M modified\0 D deleted\0R  new\0old\0C  copy\0source\0T  type\0UU conflict\0?? untracked\0"))
        let rows = model.sections.flatMap(\.rows)
        #expect(Set(rows.map(\.kind)) == Set(ChangeRow.ChangeKind.allCases))
        #expect(ChangeRow.ChangeKind.allCases.map(\.label) == ["Added", "Modified", "Deleted", "Renamed", "Copied", "Type changed", "Conflicted", "Untracked"])
        #expect(Set(ChangeRow.ChangeKind.allCases.map(\.symbolName)).count == ChangeRow.ChangeKind.allCases.count)
        #expect(rows.first { $0.kind == .renamed }?.displayPath == "old -> new")
        #expect(rows.first { $0.kind == .renamed }?.accessibilityLabel == "Renamed, old to new, staged")
    }

    @Test func `groups conflicts and duplicates staged and unstaged changes`() {
        let model = ChangesModel(entries: StatusParser.parse("MM Sources/App/Main.swift\0UU one\0AA two\0DD three\0?? untracked\0!! ignored\0"))
        #expect(model.sections.map(\.section) == [.conflicts, .staged, .unstaged, .untracked])
        #expect(model.sections.map(\.totalCount) == [3, 1, 1, 1])
        let staged = model.sections.first { $0.section == .staged }?.rows.first
        let unstaged = model.sections.first { $0.section == .unstaged }?.rows.first
        #expect(staged?.gitPath == unstaged?.gitPath)
        #expect(staged?.id != unstaged?.id)
        #expect(unstaged?.accessibilityLabel == "Modified, Sources/App/Main.swift, unstaged")
        #expect(model.summary == "6 changes: 3 conflicts, 1 staged, 1 unstaged, 1 untracked")
        let conflicts = model.sections.first { $0.section == .conflicts }?.rows ?? []
        #expect(Dictionary(uniqueKeysWithValues: conflicts.map { ($0.displayPath, $0.conflictKind) })
            == ["one": .bothModified, "two": .bothAdded, "three": .bothDeleted])
        #expect(staged?.conflictKind == nil)
    }

    @Test func `sorts paths and breaks display ties by raw bytes`() {
        let first = GitPath(bytes: [0xFE])
        let second = GitPath(bytes: [0xFF])
        let entries = [second, GitPath("z"), first, GitPath("a")].map {
            StatusEntry(gitPath: $0, originalGitPath: nil, index: .modified, worktree: .unmodified)
        }
        let model = ChangesModel(entries: entries)
        #expect(model.sections.first?.rows.map(\.gitPath) == [GitPath("a"), GitPath("z"), first, second])
        #expect(model == ChangesModel(entries: Array(entries.reversed())))
    }

    @Test func `caps across sections while preserving totals`() {
        let entries = StatusParser.parse("UU conflict\0M  staged\0MM both\0?? new\0")
        let model = ChangesModel(entries: entries, rowLimit: 2, warningCount: 2)
        #expect(model.sections.map { $0.rows.count } == [1, 1, 0, 0])
        #expect(model.sections.map(\.hiddenCount) == [0, 1, 1, 1])
        #expect(model.totalCount == 5)
        #expect(model.hiddenNote == "3 more not shown")
        #expect(model.summary == "5 changes: 1 conflict, 2 staged, 1 unstaged, 1 untracked. 3 more not shown. 2 entries could not be read")
        #expect(ChangesModel(entries: entries, rowLimit: 0).hiddenCount == 5)
    }

    @Test func `empty and singular summaries`() {
        let empty = ChangesModel(entries: StatusParser.parse("!! ignored\0"))
        #expect(empty.isEmpty)
        #expect(empty.sections.isEmpty)
        #expect(empty.summary == "No changes")
        #expect(empty.hiddenNote == nil)
        #expect(ChangesModel(entries: StatusParser.parse("?? new\0")).summary == "1 change: 0 conflicts, 0 staged, 0 unstaged, 1 untracked")
        #expect(ChangesModel(entries: [], warningCount: 1).summary == "No changes. 1 entry could not be read")
    }
}
