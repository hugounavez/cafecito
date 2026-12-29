import CafecitoCore
import Testing

struct DiffRequestTests {
    private let trackedPrefix = [
        "-c", "core.fsmonitor=false", "--literal-pathspecs", "diff", "--no-color", "--no-ext-diff",
        "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/", "--submodule=short", "-M", "--find-copies-harder",
    ]

    @Test func `tracked changes use their own section and never no-index`() throws {
        for (status, section, suffix) in [
            ("M ", ChangeSection.staged, ["--cached", "--", "file"]),
            (" M", .unstaged, ["--", "file"]),
            (" D", .unstaged, ["--", "file"]),
        ] {
            let model = ChangesModel(entries: StatusParser.parse("\(status) file\0"))
            #expect(model.sections.map(\.section) == [section])
            let row = try #require(model.sections.first?.rows.first)
            #expect(DiffRequest(row: row) == .git(arguments: trackedPrefix + suffix, allowedStatuses: [0]))
        }
    }

    @Test func `renames and copies include the source before the destination`() throws {
        for status in ["RM", "CM"] {
            let model = ChangesModel(entries: StatusParser.parse("\(status) new\0old\0"))
            let staged = try #require(model.sections.first?.rows.first)
            let unstaged = try #require(model.sections.last?.rows.first)
            #expect(staged.originalGitPath == GitPath("old"))
            #expect(unstaged.originalGitPath == nil)
            #expect(DiffRequest(row: staged) == .git(arguments: trackedPrefix + ["--cached", "--", "old", "new"], allowedStatuses: [0]))
            #expect(DiffRequest(row: unstaged) == .git(arguments: trackedPrefix + ["--", "new"], allowedStatuses: [0]))
        }
        let model = ChangesModel(entries: StatusParser.parse("R  new\0old\0"))
        let row = try #require(model.sections.first?.rows.first)
        #expect(DiffRequest(row: row) == .git(arguments: trackedPrefix + ["--cached", "--", "old", "new"], allowedStatuses: [0]))
    }

    @Test func `untracked files directories and conflicts use distinct requests`() throws {
        let model = ChangesModel(entries: StatusParser.parse("?? file\0?? folder/\0UU conflict\0"))
        let rows = model.sections.flatMap(\.rows)
        let file = try #require(rows.first { $0.displayPath == "file" })
        let folder = try #require(rows.first { $0.displayPath == "folder/" })
        let conflict = try #require(rows.first { $0.section == .conflicts })
        #expect(DiffRequest(row: file) == .git(arguments: [
            "diff", "--no-index", "--no-color", "--no-ext-diff",
            "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/", "--", "/dev/null", "./file",
        ], allowedStatuses: [0, 1]))
        #expect(DiffRequest(row: folder) == .untrackedDirectory)
        #expect(DiffRequest(row: conflict) == .conflict)
    }

    @Test func `paths are raw argument elements after the separator`() throws {
        for path in ["-file", "with spaces", "with \"quotes\"", "new\nline", "café ☕", ":(glob)*"] {
            let entry = StatusEntry(path: path, originalPath: nil, index: .modified, worktree: .unmodified)
            let row = try #require(ChangesModel(entries: [entry]).sections.first?.rows.first)
            #expect(DiffRequest(row: row) == .git(arguments: trackedPrefix + ["--cached", "--", path], allowedStatuses: [0]))
        }
    }

    @Test func `invalid UTF8 in either path cannot be passed to Git`() throws {
        let invalid = GitPath(bytes: [0xFF])
        let entries = [
            StatusEntry(gitPath: invalid, originalGitPath: nil, index: .modified, worktree: .unmodified),
            StatusEntry(gitPath: GitPath("new"), originalGitPath: invalid, index: .renamed, worktree: .unmodified),
            StatusEntry(gitPath: invalid, originalGitPath: nil, index: .untracked, worktree: .untracked),
        ]
        let rows = ChangesModel(entries: entries).sections.flatMap(\.rows)
        #expect(rows.count == 3)
        #expect(rows.allSatisfy { DiffRequest(row: $0) == .unreadablePath })
    }
}
