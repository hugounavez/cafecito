import CafecitoCore
import CafecitoData
import Foundation
import Testing

private actor FakeGitRunner: GitRunner {
    private let result: Result<GitOutput, GitError>
    private(set) var arguments: [String]?
    private(set) var folder: URL?

    init(_ result: Result<GitOutput, GitError>) {
        self.result = result
    }

    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        self.arguments = arguments
        self.folder = folder
        return try result.get()
    }
}

struct WorktreeListerTests {
    @Test(arguments: ["/project", "/project/src/nested"])
    func `passes arguments and folder through and parses output`(path: String) async throws {
        let folder = URL(filePath: path)
        let runner = FakeGitRunner(.success(GitOutput(
            status: 0,
            standardOutput: "worktree /project\nHEAD abc\nbranch refs/heads/main\n",
            standardError: "",
        )))
        let worktrees = try await WorktreeLister(runner: runner).worktrees(inFolder: folder)
        #expect(worktrees == [Worktree(path: "/project", head: .branch("main"), commit: "abc")])
        #expect(await runner.arguments == ["worktree", "list", "--porcelain"])
        #expect(await runner.folder == folder)
    }

    @Test(arguments: [
        (GitOutput(status: 128, standardOutput: "", standardError: "fatal: not a git repository"), GitError.notARepository(folder: "/project")),
        (GitOutput(status: 1, standardOutput: "", standardError: "fatal: permission denied\n"), .failed(status: 1, message: "fatal: permission denied\n")),
        (GitOutput(status: 0, standardOutput: "", standardError: ""), .unexpectedOutput),
    ])
    func `surfaces command and parser errors`(output: GitOutput, error: GitError) async {
        let lister = WorktreeLister(runner: FakeGitRunner(.success(output)))
        await #expect(throws: error) {
            try await lister.worktrees(inFolder: URL(filePath: "/project"))
        }
    }

    @Test(arguments: [
        GitError.gitNotInstalled,
        .timedOut(seconds: 10),
        .folderUnavailable(folder: "/project"),
    ])
    func `propagates runner errors`(error: GitError) async {
        let lister = WorktreeLister(runner: FakeGitRunner(.failure(error)))
        await #expect(throws: error) {
            try await lister.worktrees(inFolder: URL(filePath: "/project"))
        }
    }
}
