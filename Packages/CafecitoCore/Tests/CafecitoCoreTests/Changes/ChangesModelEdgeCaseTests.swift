import CafecitoCore
import Testing

struct ChangesModelEdgeCaseTests {
    @Test func `worktree-only deletion is a single unstaged row`() {
        let model = ChangesModel(entries: StatusParser.parse(" D gone\0"))
        #expect(model.sections.map(\.section) == [.unstaged])
        let row = model.sections.first?.rows.first
        #expect(row?.kind == .deleted)
        #expect(row?.kind.label == "Deleted")
        #expect(row?.accessibilityLabel == "Deleted, gone, unstaged")
    }

    @Test func `index-only addition is a staged added row`() {
        let model = ChangesModel(entries: StatusParser.parse("A  fresh\0"))
        #expect(model.sections.map(\.section) == [.staged])
        let row = model.sections.first?.rows.first
        #expect(row?.kind == .added)
        #expect(row?.kind.label == "Added")
        #expect(row?.kind.symbolName == "plus.circle")
    }

    @Test func `staged rename with unstaged edit splits into two rows`() {
        let model = ChangesModel(entries: StatusParser.parse("RM new\0old\0"))
        let staged = model.sections.first { $0.section == .staged }?.rows.first
        #expect(staged?.kind == .renamed)
        #expect(staged?.displayPath == "old -> new")
        let unstaged = model.sections.first { $0.section == .unstaged }?.rows.first
        #expect(unstaged?.kind == .modified)
        #expect(unstaged?.displayPath == "new")
    }

    @Test func `caps 2500 untracked files at the default limit`() {
        let porcelain = (0 ..< 2500).map { "?? file-\($0)\0" }.joined()
        let model = ChangesModel(entries: StatusParser.parse(porcelain))
        let untracked = model.sections.first { $0.section == .untracked }
        #expect(untracked?.rows.count == 2000)
        #expect(untracked?.totalCount == 2500)
        #expect(model.hiddenCount == 500)
        #expect(model.hiddenNote == "500 more not shown")
    }

    @Test func `sorts untracked rows by raw bytes`() {
        let model = ChangesModel(entries: StatusParser.parse("?? b\0?? a\0?? C\0"))
        #expect(model.sections.first?.rows.map(\.gitPath) == [GitPath("C"), GitPath("a"), GitPath("b")])
    }

    @Test func `sections carry titles in canonical order`() {
        let model = ChangesModel(entries: StatusParser.parse("UU both\0A  added\0 M modified\0?? untracked\0"))
        #expect(model.sections.allSatisfy { !$0.section.title.isEmpty })
        #expect(model.sections.map(\.section) == [.conflicts, .staged, .unstaged, .untracked])
    }
}
