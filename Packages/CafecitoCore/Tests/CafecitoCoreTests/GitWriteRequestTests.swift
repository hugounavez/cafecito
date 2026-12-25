import CafecitoCore
import Testing

struct GitWriteRequestTests {
    private func rows(_ status: String) -> [ChangeRow] {
        ChangesModel(entries: StatusParser.parse(status)).sections.flatMap(\.rows)
    }

    @Test func `staging an unstaged row adds literal pathspecs after the separator`() throws {
        let row = try #require(rows(" M file\0").first)
        let plan = GitWriteRequest(action: .stage, rows: [row]).plan(hasHead: true)
        #expect(plan.commands.count == 1)
        let command = try #require(plan.commands.first)
        #expect(command.arguments == ["--literal-pathspecs", "add", "--", "file"])
        #expect(command.paths == [GitPath("file")])
    }

    @Test func `staging an untracked directory stages the directory path itself`() throws {
        let row = try #require(rows("?? folder/\0").first)
        let plan = GitWriteRequest(action: .stage, rows: [row]).plan(hasHead: false)
        let command = try #require(plan.commands.first)
        #expect(command.paths == [GitPath("folder/")])
        #expect(command.arguments.last == "folder/")
    }

    @Test func `hostile paths stay single raw arguments after the separator`() throws {
        for path in ["-x", "with space", "with \"quote\"", "café ☕", "new\nline"] {
            let entry = StatusEntry(path: path, originalPath: nil, index: .unmodified, worktree: .modified)
            let row = try #require(ChangesModel(entries: [entry]).sections.first?.rows.first)
            let command = try #require(
                GitWriteRequest(action: .stage, rows: [row]).plan(hasHead: true).commands.first
            )
            #expect(command.arguments == ["--literal-pathspecs", "add", "--", path])
            #expect(command.paths == [GitPath(path)])
        }
    }

    @Test func `unstage uses restore with a head and cached removal without one`() throws {
        let row = try #require(rows("M  file\0").first)
        let request = GitWriteRequest(action: .unstage, rows: [row])
        let withHead = try #require(request.plan(hasHead: true).commands.first)
        #expect(withHead.arguments == ["--literal-pathspecs", "restore", "--staged", "--", "file"])
        let withoutHead = try #require(request.plan(hasHead: false).commands.first)
        #expect(withoutHead.arguments == ["--literal-pathspecs", "rm", "--cached", "-f", "-q", "--ignore-unmatch", "--", "file"])
    }

    @Test func `unstaging a staged rename passes both paths in one command`() throws {
        let row = try #require(rows("R  new\0old\0").first)
        let plan = GitWriteRequest(action: .unstage, rows: [row]).plan(hasHead: true)
        #expect(plan.commands.count == 1)
        let command = try #require(plan.commands.first)
        #expect(Set(command.paths) == Set([GitPath("new"), GitPath("old")]))
        #expect(command.paths.count == 2)
    }

    @Test func `unstaging a copy affects only its destination`() throws {
        let row = try #require(rows("C  copy\0source\0").first)
        #expect(row.kind == .copied)
        #expect(row.originalGitPath == GitPath("source"))
        let command = try #require(GitWriteRequest(action: .unstage, rows: [row]).plan(hasHead: true).commands.first)
        #expect(command.arguments == ["--literal-pathspecs", "restore", "--staged", "--", "copy"])
        #expect(command.paths == [GitPath("copy")])
    }

    @Test func `stage and unstage everything use whole repository arguments`() throws {
        let stage = GitWriteRequest.all(.stage).plan(hasHead: true)
        #expect(stage.commands == [GitWriteCommand(arguments: ["add", "-A"], paths: [])])
        let unstage = GitWriteRequest.all(.unstage).plan(hasHead: true)
        #expect(unstage.commands == [GitWriteCommand(arguments: ["restore", "--staged", "."], paths: [])])
        let noHead = GitWriteRequest.all(.unstage).plan(hasHead: false)
        #expect(noHead.commands == [GitWriteCommand(arguments: ["reset", "-q"], paths: [])])
    }

    @Test func `large row sets are split into chunks of the chunk size`() throws {
        let statuses = (0..<450).map { index -> String in
            let number = String(index)
            let padded = number.count < 3 ? String(repeating: "0", count: 3 - number.count) + number : number
            return "?? f\(padded)\0"
        }
        let rows = ChangesModel(entries: StatusParser.parse(statuses.joined())).sections.flatMap(\.rows)
        #expect(rows.count == 450)
        let plan = GitWriteRequest(action: .stage, rows: rows).plan(hasHead: true)
        #expect(plan.commands.map(\.paths.count) == [200, 200, 50])
        let concatenated = plan.commands.flatMap(\.paths)
        #expect(concatenated.count == 450)
        #expect(Set(concatenated) == Set(rows.map(\.gitPath)))
        #expect(concatenated == rows.map(\.gitPath))
    }

    @Test func `rename paths are never split across a chunk boundary`() throws {
        let statuses = (0..<199).map { index -> String in
            let number = String(index)
            let padded = number.count < 3 ? String(repeating: "0", count: 3 - number.count) + number : number
            return "M  a\(padded)\0"
        } + ["R  new\0old\0"]
        let rows = ChangesModel(entries: StatusParser.parse(statuses.joined())).sections.flatMap(\.rows)
        #expect(rows.count == 200)
        let plan = GitWriteRequest(action: .unstage, rows: rows).plan(hasHead: true)
        #expect(plan.commands.count == 2)
        let first = try #require(plan.commands.first)
        #expect(first.paths.count == 199)
        let second = try #require(plan.commands.dropFirst().first)
        #expect(second.paths.count == 2)
        #expect(Set(second.paths) == Set([GitPath("new"), GitPath("old")]))
    }

    @Test func `rows from the wrong section are ignored`() throws {
        let staged = try #require(rows("M  file\0").first)
        let untracked = try #require(rows("?? file\0").first)
        let conflict = try #require(rows("UU c\0").first)
        #expect(GitWriteRequest(action: .stage, rows: [staged]).plan(hasHead: true).commands.isEmpty)
        #expect(GitWriteRequest(action: .unstage, rows: [untracked]).plan(hasHead: true).commands.isEmpty)
        #expect(GitWriteRequest(action: .stage, rows: [conflict]).plan(hasHead: true).commands.isEmpty)
        #expect(GitWriteRequest(action: .unstage, rows: [conflict]).plan(hasHead: true).commands.isEmpty)
    }

    @Test func `duplicate rows contribute each path once`() throws {
        let row = try #require(rows(" M file\0").first)
        let command = try #require(
            GitWriteRequest(action: .stage, rows: [row, row]).plan(hasHead: true).commands.first
        )
        #expect(command.paths == [GitPath("file")])
        #expect(command.arguments == ["--literal-pathspecs", "add", "--", "file"])
    }

    @Test func `paths that are not valid UTF 8 are reported unreadable and produce no commands`() throws {
        let invalid = GitPath(bytes: [0x66, 0xFF])
        let entry = StatusEntry(gitPath: invalid, originalGitPath: nil, index: .unmodified, worktree: .modified)
        let row = try #require(ChangesModel(entries: [entry]).sections.first?.rows.first)
        let plan = GitWriteRequest(action: .stage, rows: [row]).plan(hasHead: true)
        #expect(plan.unreadablePaths == [invalid])
        #expect(plan.commands.isEmpty)
    }
}

struct GitWriteControlsTests {
    private func rows(_ status: String) -> [ChangeRow] {
        ChangesModel(entries: StatusParser.parse(status)).sections.flatMap(\.rows)
    }

    @Test func `row actions follow the section with no action for conflicts`() {
        #expect(GitWriteControls.rowAction(for: .unstaged) == .stage)
        #expect(GitWriteControls.rowAction(for: .untracked) == .stage)
        #expect(GitWriteControls.rowAction(for: .staged) == .unstage)
        #expect(GitWriteControls.rowAction(for: .conflicts) == nil)
    }

    @Test func `only the first stageable section has a Stage All header`() {
        let model = ChangesModel(entries: StatusParser.parse("UU conflict\0M  staged\0 M modified\0?? new\0"))
        #expect(GitWriteControls.headerAction(for: .unstaged, in: model) == .stage)
        #expect(GitWriteControls.headerAction(for: .untracked, in: model) == nil)
        #expect(GitWriteControls.headerAction(for: .staged, in: model) == .unstage)
        #expect(GitWriteControls.headerAction(for: .conflicts, in: model) == nil)

        let untrackedOnly = ChangesModel(entries: StatusParser.parse("?? new\0"))
        #expect(GitWriteControls.headerAction(for: .untracked, in: untrackedOnly) == .stage)
        #expect(GitWriteControls.headerAction(for: .unstaged, in: untrackedOnly) == nil)

        let empty = ChangesModel(entries: [])
        #expect(GitWriteControls.headerAction(for: .untracked, in: empty) == nil)
    }

    @Test func `header buttons require rows and no busy state or conflicts`() {
        #expect(GitWriteControls.isEnabled(rowCount: 0, isBusy: false, hasConflicts: false) == false)
        #expect(GitWriteControls.isEnabled(rowCount: 3, isBusy: false, hasConflicts: false) == true)
        #expect(GitWriteControls.isEnabled(rowCount: 3, isBusy: true, hasConflicts: false) == false)
        #expect(GitWriteControls.isEnabled(rowCount: 3, isBusy: false, hasConflicts: true) == false)
    }

    @Test func `header help explains the action or why conflicts disable it`() {
        #expect(GitWriteControls.headerHelp(.stage, hasConflicts: false) == "Stage every change in the repository, including untracked files")
        #expect(GitWriteControls.headerHelp(.unstage, hasConflicts: false) == "Unstage every staged change in the repository")
        for action in [GitWriteAction.stage, .unstage] {
            #expect(GitWriteControls.headerHelp(action, hasConflicts: true) == "Unavailable while there are conflicts: resolve them first")
        }
    }

    @Test func `row labels use the file name of the path`() throws {
        let entry = StatusEntry(path: "Sources/Main.swift", originalPath: nil, index: .unmodified, worktree: .modified)
        let unstaged = try #require(ChangesModel(entries: [entry]).sections.first?.rows.first)
        #expect(GitWriteControls.rowLabel(.stage, row: unstaged) == "Stage Main.swift")
        let staged = try #require(rows("M  Sources/Main.swift\0").first)
        #expect(GitWriteControls.rowLabel(.unstage, row: staged) == "Unstage Main.swift")
    }

    @Test func `row help explains that staging an untracked directory includes its contents`() throws {
        let folder = try #require(rows("?? folder/\0").first)
        #expect(GitWriteControls.rowHelp(.stage, row: folder).contains("everything inside it"))
        let file = try #require(rows("?? file\0").first)
        #expect(GitWriteControls.rowHelp(.stage, row: file) == "Stage file")
        let staged = try #require(rows("M  file\0").first)
        #expect(GitWriteControls.rowHelp(.unstage, row: staged) == "Unstage file")
    }

    @Test func `header labels name the action`() {
        #expect(GitWriteControls.headerLabel(.stage) == "Stage All")
        #expect(GitWriteControls.headerLabel(.unstage) == "Unstage All")
    }

    @Test func `staging moves the selection to the staged row`() throws {
        let before = ChangesModel(entries: StatusParser.parse(" M file\0"))
        let row = try #require(before.sections.flatMap(\.rows).first)
        let after = ChangesModel(entries: StatusParser.parse("M  file\0"))
        let request = GitWriteRequest(action: .stage, rows: [row])
        #expect(
            GitWriteControls.selection(after: request, previous: row.id, in: after)
                == ChangeRowID(section: .staged, gitPath: GitPath("file"))
        )
    }

    @Test func `unstaging a new file moves the selection to its untracked row`() throws {
        let before = ChangesModel(entries: StatusParser.parse("A  file\0"))
        let row = try #require(before.sections.flatMap(\.rows).first)
        let after = ChangesModel(entries: StatusParser.parse("?? file\0"))
        let request = GitWriteRequest(action: .unstage, rows: [row])
        #expect(
            GitWriteControls.selection(after: request, previous: row.id, in: after)
                == ChangeRowID(section: .untracked, gitPath: GitPath("file"))
        )
    }

    @Test func `selection is nil when the previous row is gone or absent`() throws {
        let before = ChangesModel(entries: StatusParser.parse(" M file\0"))
        let row = try #require(before.sections.flatMap(\.rows).first)
        let empty = ChangesModel(entries: [])
        let request = GitWriteRequest(action: .stage, rows: [row])
        #expect(GitWriteControls.selection(after: request, previous: row.id, in: empty) == nil)
        #expect(GitWriteControls.selection(after: request, previous: nil, in: before) == nil)
    }

    @Test func `an unaffected selected row is kept while it still exists`() throws {
        let before = ChangesModel(entries: StatusParser.parse("M  file\0 M other\0"))
        let rows = before.sections.flatMap(\.rows)
        let staged = try #require(rows.first { $0.section == .staged })
        let unstaged = try #require(rows.first { $0.section == .unstaged })
        let request = GitWriteRequest(action: .stage, rows: [unstaged])
        #expect(GitWriteControls.selection(after: request, previous: staged.id, in: before) == staged.id)
        let after = ChangesModel(entries: StatusParser.parse(" M other\0"))
        #expect(GitWriteControls.selection(after: request, previous: staged.id, in: after) == nil)
    }

    @Test func `stage all keeps the moved row selected`() throws {
        let before = ChangesModel(entries: StatusParser.parse(" M file\0"))
        let row = try #require(before.sections.flatMap(\.rows).first)
        let after = ChangesModel(entries: StatusParser.parse("M  file\0"))
        let request = GitWriteRequest.all(.stage)
        #expect(
            GitWriteControls.selection(after: request, previous: row.id, in: after)
                == ChangeRowID(section: .staged, gitPath: GitPath("file"))
        )
    }

    @Test func `staging one state of a doubly changed file keeps the other selection`() throws {
        let model = ChangesModel(entries: StatusParser.parse("MM file\0"))
        let rows = model.sections.flatMap(\.rows)
        let staged = try #require(rows.first { $0.section == .staged })
        let unstaged = try #require(rows.first { $0.section == .unstaged })
        let request = GitWriteRequest(action: .stage, rows: [unstaged])
        #expect(GitWriteControls.selection(after: request, previous: staged.id, in: model) == staged.id)
    }
}

struct GitWriteFailureTests {
    @Test func `index lock failures are flagged and explained`() {
        let error = GitError.failed(
            status: 128,
            message: "fatal: Unable to create '/r/.git/index.lock': File exists."
        )
        let command = GitWriteCommand(arguments: ["add", "--", "file"], paths: [GitPath("file")])
        let failure = GitWriteFailure(error: error, command: command, completedCommands: 0, totalCommands: 1)
        #expect(failure.isIndexLocked)
        #expect(failure.message.contains("index.lock"))
    }

    @Test func `other failures keep the message from git`() {
        let error = GitError.failed(status: 1, message: "the actual git complaint")
        let failure = GitWriteFailure(error: error, command: nil, completedCommands: 0, totalCommands: 1)
        #expect(!failure.isIndexLocked)
        #expect(failure.message == "the actual git complaint")
    }

    @Test func `summary lists at most three failed paths`() {
        let paths = (1...5).map { GitPath("f\($0)") }
        let command = GitWriteCommand(arguments: ["add", "--"], paths: paths)
        let failure = GitWriteFailure(error: GitError.cancelled, command: command, completedCommands: 0, totalCommands: 1)
        #expect(failure.summary.contains("Failed on: f1, f2, f3"))
        #expect(failure.summary.contains("and 2 more"))
        #expect(!failure.summary.contains("f4"))
    }

    @Test func `summary reports partial progress when some steps finished`() {
        let failure = GitWriteFailure(error: GitError.cancelled, command: nil, completedCommands: 1, totalCommands: 3)
        #expect(failure.summary.contains("1 of 3 steps"))
    }

    @Test func `unreadable paths failure mentions UTF 8`() {
        let failure = GitWriteFailure.unreadable(paths: [GitPath(bytes: [0xFF])])
        #expect(failure.message.contains("UTF-8"))
        #expect(!failure.isIndexLocked)
    }
}
