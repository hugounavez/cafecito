import CafecitoCore
import CafecitoData
import Foundation
import Testing

private actor DiffGitRunner: GitRunner {
    private var results: [Result<GitOutput, GitError>]
    private(set) var arguments: [[String]] = []
    private(set) var folders: [URL] = []

    init(_ results: [Result<GitOutput, GitError>]) {
        self.results = results
    }

    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        self.arguments.append(arguments)
        folders.append(folder)
        guard !results.isEmpty else { throw .unexpectedOutput }
        return try results.removeFirst().get()
    }
}

struct DiffLoaderTests {
    private func row(_ status: String) throws -> ChangeRow {
        try #require(ChangesModel(entries: StatusParser.parse(status)).sections.first?.rows.first)
    }

    @Test func placeholders() async throws {
        let runner = DiffGitRunner([])
        let loader = DiffLoader(git: GitService(runner: runner))
        let folder = URL(filePath: "/example")
        let invalid = StatusEntry(gitPath: GitPath(bytes: [255]), originalGitPath: nil, index: .modified, worktree: .unmodified)
        let unreadable = try #require(ChangesModel(entries: [invalid]).sections.first?.rows.first)
        #expect(await loader.load(row: unreadable, folder: folder) == .notShown("This path is not valid UTF-8, so its diff cannot be shown."))
        #expect(try await loader.load(row: row("UU file\0"), folder: folder) == .notShown("Conflict: see conflict preview"))
        #expect(try await loader.load(row: row("?? dir/\0"), folder: folder) == .notShown("Untracked directory: Git lists it as a whole. Select a file inside it after adding it, or open the folder in Finder."))
        #expect(await runner.arguments.isEmpty)
    }

    @Test func `untracked status one`() async throws {
        try await withTemporaryDirectory { root in
            try Data("new\n".utf8).write(to: root.appending(path: "file"))
            let nested = root.appending(path: "nested", directoryHint: .isDirectory)
            let runner = DiffGitRunner([
                .success(GitOutput(status: 0, standardOutput: root.path + "\n", standardError: "")),
                .success(GitOutput(status: 1, standardOutput: "diff --git a/file b/file\nnew file mode 100644\n--- /dev/null\n+++ b/file\n@@ -0,0 +1 @@\n+new\n", standardError: "")),
            ])
            let selected = try row("?? file\0")
            let result = await DiffLoader(git: GitService(runner: runner)).load(row: selected, folder: nested)
            guard case let .loaded(model) = result else {
                Issue.record("Expected loaded diff")
                return
            }
            #expect(model.addedCount == 1)
            #expect(await runner.folders.map(\.path) == [nested.path, root.path])
            let prefix = ["--no-pager", "--no-optional-locks", "-c", "color.ui=false"]
            let args = [
                "diff", "--no-index", "--no-color", "--no-ext-diff",
                "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/", "--", "/dev/null", "./file",
            ]
            try #require(DiffRequest(row: selected) == .git(arguments: args, allowedStatuses: [0, 1]))
            #expect(await runner.arguments == [prefix + ["rev-parse", "--show-toplevel"], prefix + args])
        }
    }

    @Test func `untracked status one with only error output`() async throws {
        try await withTemporaryDirectory { root in
            try Data("new\n".utf8).write(to: root.appending(path: "file"))
            let runner = DiffGitRunner([
                .success(GitOutput(status: 0, standardOutput: root.path + "\n", standardError: "")),
                .success(GitOutput(status: 1, standardOutput: "", standardError: " error reading file \n")),
            ])
            let result = try await DiffLoader(git: GitService(runner: runner)).load(row: row("?? file\0"), folder: root)
            #expect(result == .failed("error reading file"))
        }
    }

    @Test func `errors and cancellation`() async throws {
        let folder = URL(filePath: "/example")
        let selected = try row(" M file\0")
        for error in [GitError.cancelled, .notARepository(folder: folder.path), .failed(status: 2, message: "failure\n")] {
            let runner = DiffGitRunner([.failure(error)])
            let result = await DiffLoader(git: GitService(runner: runner)).load(row: selected, folder: folder)
            switch error {
            case .cancelled: #expect(result == nil)
            case .notARepository: #expect(result == .failed("This folder is not inside a Git repository."))
            default: #expect(result == .failed("failure"))
            }
        }
        let runner = DiffGitRunner([
            .success(GitOutput(status: 0, standardOutput: folder.path + "\n", standardError: "")),
            .failure(.failed(status: 7, message: "diff failed")),
        ])
        #expect(await DiffLoader(git: GitService(runner: runner)).load(row: selected, folder: folder) == .failed("diff failed"))
    }
}
