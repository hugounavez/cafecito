import CafecitoCore
import Testing

struct DiscardPlanTests {
    private func model(_ status: String, limit: Int = 2000) -> ChangesModel {
        ChangesModel(entries: StatusParser.parse(status), rowLimit: limit)
    }

    @Test func refusals() {
        for (status, refusal): (String, DiscardRefusal) in [
            ("", .empty), ("UU file\0", .conflicted(GitPath("file"))),
            ("M  file\0", .stagedRow(GitPath("file"))),
            (" M file\0?? new\0", .mixedSections),
            (" A file\0", .intentToAdd(GitPath("file"))),
        ] {
            let model = model(status)
            #expect(DiscardPlan.make(rows: model.sections.flatMap(\.rows), in: model) == .failure(refusal))
        }
        for path in ["", "../file", "/file", ".git/x", "a/./b", ".GIT/x", "a/../b", "a//b", "a/..", "a\0b"] {
            let model = ChangesModel(entries: [
                StatusEntry(path: path, originalPath: nil, index: .untracked, worktree: .untracked),
            ])
            #expect(DiscardPlan.make(rows: model.sections.flatMap(\.rows), in: model) == .failure(.unsafePath(GitPath(path))))
        }
        let invalid = GitPath(bytes: [255])
        let unreadable = ChangesModel(entries: [
            StatusEntry(gitPath: invalid, originalGitPath: nil, index: .untracked, worktree: .untracked),
        ])
        #expect(DiscardPlan.section(.untracked, in: unreadable) == .failure(.unreadablePath([invalid])))
        #expect(DiscardPlan.section(.untracked, in: model("?? a\0?? b\0", limit: 1)) == .failure(.tooManyRows(hidden: 1)))
    }

    @Test func `tracked commands and staging`() throws {
        let model = model("MM -x\0 D with space\0 M new\nline\0?? renamed/\0")
        let rows = try #require(model.sections.first { $0.section == .unstaged }).rows
        let plan = try DiscardPlan.make(rows: rows + rows, in: model).get()
        #expect(plan.rows == rows)
        #expect(plan.alsoStaged == [GitPath("-x")])
        #expect(plan.commands() == [
            GitWriteCommand(arguments: ["--literal-pathspecs", "restore", "--worktree", "--"] + rows.map { $0.gitPath.display }, paths: rows.map(\.gitPath)),
        ])
    }

    @Test func `untracked commands and chunks`() throws {
        let model = model("?? folder/\0?? -x\0?? with space\0?? new\nline\0")
        let plan = try DiscardPlan.section(.untracked, in: model).get()
        #expect(plan.commands().map(\.arguments) == [
            ["--literal-pathspecs", "clean", "-f", "--", "-x", "new\nline", "with space"],
            ["--literal-pathspecs", "clean", "-fd", "--", "folder/"],
        ])
        let large = self.model((0 ..< 401).map { "?? f\($0)\0" }.joined())
        #expect(try DiscardPlan.section(.untracked, in: large).get().commands().map(\.paths.count) == [200, 200, 1])
    }

    @Test func `verifies section membership and kinds`() throws {
        let original = model(" M a\0 D b\0?? renamed\0")
        let plan = try DiscardPlan.section(.unstaged, in: original).get()
        #expect(plan.verify(against: original) == nil)
        for status in [" M a\0", " M a\0 M b\0", " M a\0 D b\0 M c\0", " M a\0 D b\0?? renamed\0"] {
            let fresh = model(status, limit: status.contains("renamed") ? 1 : 2000)
            #expect(plan.verify(against: fresh) == .stale)
        }
    }
}
