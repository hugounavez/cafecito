import CafecitoCore
import CafecitoData
import Foundation
import Testing

private func gitWorks() -> Bool {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/git")
    process.arguments = ["--version"]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    } catch {
        return false
    }
}

@Suite(.enabled(if: gitWorks(), "git is not installed"))
struct ConflictPreviewLoaderRealRepositoryTests {
    private func write(_ text: String, in folder: URL) throws {
        try Data(text.utf8).write(to: folder.appending(path: "file.txt"))
    }

    private func commit(_ text: String, in folder: URL, git: GitService) async throws {
        try write(text, in: folder)
        _ = try await git.run(["add", "-A"], in: folder)
        _ = try await git.run(["commit", "-m", "Change"], in: folder)
    }

    private func conflictRow(in folder: URL, git: GitService) async throws -> ChangeRow {
        guard case .loaded(let model) = await ChangesLoader(git: git).load(folder: folder),
              let row = model.sections.first(where: { $0.section == .conflicts })?.rows.first
        else { throw GitError.unexpectedOutput }
        return row
    }

    @Test func `loads a real merge conflict into a preview and notices when it is resolved`() async throws {
        try await withRepository { folder, git in
            try await commit("one\ntwo\nthree\n", in: folder, git: git)
            _ = try await git.run(["checkout", "-b", "feature"], in: folder)
            try await commit("one\nTHEIRS\nthree\n", in: folder, git: git)
            _ = try await git.run(["checkout", "main"], in: folder)
            try await commit("one\nOURS\nthree\n", in: folder, git: git)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [0, 1])

            let row = try await conflictRow(in: folder, git: git)
            #expect(row.conflictKind == .bothModified)
            let loader = ConflictPreviewLoader(git: git)
            guard case .loaded(let model)? = await loader.load(row: row, folder: folder) else {
                Issue.record("Expected a loaded conflict preview")
                return
            }
            #expect(model.kindTitle == "Both modified")
            #expect(model.operationTitle == "Merging feature into main")
            #expect(model.pane(.ours)?.title == "Ours (main (current))")
            #expect(model.pane(.theirs)?.title == "Theirs (feature (incoming))")
            guard case .lines(let ours)? = model.pane(.ours)?.body, case .lines(let theirs)? = model.pane(.theirs)?.body,
                  case .lines(let working)? = model.pane(.workingTree)?.body
            else {
                Issue.record("Expected text panes")
                return
            }
            #expect(ours.map(\.text) == ["one", "OURS", "three"])
            #expect(ours.map(\.marker) == [" ", "+", " "])
            #expect(theirs.map(\.text) == ["one", "THEIRS", "three"])
            #expect(working.contains { $0.text.hasPrefix("<<<<<<<") })

            try write("resolved\n", in: folder)
            _ = try await git.run(["add", "file.txt"], in: folder)
            #expect(await loader.load(row: row, folder: folder) == .notConflicted("file.txt"))
        }
    }

    @Test func `reports a failure for a folder that is not a repository`() async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: environment(in: folder)))
            let entries = StatusParser.parse("UU file.txt\0")
            let row = try #require(ChangesModel(entries: entries).sections.first?.rows.first)
            guard case .failed(let message)? = await ConflictPreviewLoader(git: git).load(row: row, folder: folder) else {
                Issue.record("Expected a failure")
                return
            }
            #expect(!message.isEmpty)
        }
    }

    @Test func `returns nil when cancelled before reading`() async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: environment(in: folder)))
            let row = try #require(ChangesModel(entries: StatusParser.parse("UU file.txt\0")).sections.first?.rows.first)
            let task = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return await ConflictPreviewLoader(git: git).load(row: row, folder: folder)
            }
            #expect(await task.value == nil)
        }
    }

    private func environment(in folder: URL) -> [String: String] {
        ["HOME": folder.path, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]
    }

    private func withRepository(_ body: (URL, GitService) async throws -> Void) async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: environment(in: folder)))
            _ = try await git.run(["init", "--template=", "-b", "main"], in: folder)
            _ = try await git.run(["config", "user.name", "Test"], in: folder)
            _ = try await git.run(["config", "user.email", "test@example.com"], in: folder)
            _ = try await git.run(["config", "commit.gpgsign", "false"], in: folder)
            try await body(folder, git)
        }
    }
}
