import CafecitoCore
import CafecitoData
import Foundation
import Testing

private actor ChangesGitRunner: GitRunner {
    let result: Result<GitOutput, GitError>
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

struct ChangesLoaderTests {
    private let folder = URL(filePath: "/example")

    @Test func `loads status with exact arguments and reports parser warnings`() async {
        let runner = ChangesGitRunner(.success(GitOutput(
            status: 0,
            standardOutput: "R  new name\0old name\0?? file with spaces\0bad\0",
            standardError: "",
        )))
        let result = await ChangesLoader(git: GitService(runner: runner)).load(folder: folder)
        #expect(await runner.arguments == ["--no-pager", "--no-optional-locks", "-c", "color.ui=false", "-c", "core.fsmonitor=false", "status", "--porcelain=v1", "-z", "--untracked-files=normal"])
        #expect(await runner.folder == folder)
        guard case .loaded(let model) = result else {
            Issue.record("Expected loaded changes")
            return
        }
        #expect(model.warningCount == 1)
        #expect(model.sections.flatMap(\.rows).map(\.displayPath) == ["old name -> new name", "file with spaces"])
    }

    @Test func `preserves unreadable status paths for discard refusal`() async throws {
        let bytes = Data([63, 63, 32, 255, 0])
        let runner = ChangesGitRunner(.success(GitOutput(
            status: 0, standardOutput: String(decoding: bytes, as: UTF8.self),
            standardError: "", standardOutputData: bytes,
        )))
        let result = await ChangesLoader(git: GitService(runner: runner)).load(folder: folder)
        guard case .loaded(let model) = result else {
            Issue.record("Expected loaded changes")
            return
        }
        #expect(DiscardPlan.section(.untracked, in: model) == .failure(.unreadablePath([GitPath(bytes: [255])])))
    }

    @Test func `maps repository and git failures`() async {
        let outside = ChangesGitRunner(.success(GitOutput(status: 128, standardOutput: "", standardError: "fatal: not a git repository")))
        let result = await ChangesLoader(git: GitService(runner: outside)).load(folder: folder)
        #expect(result == .notARepository(folder: folder.path))
        #expect(result?.message == "This folder is not inside a Git repository.")
        let failed = ChangesGitRunner(.success(GitOutput(status: 2, standardOutput: "", standardError: "failure\n")))
        #expect(await ChangesLoader(git: GitService(runner: failed)).load(folder: folder) == .gitFailed(message: "failure"))
    }

    @Test func `returns nil when cancelled`() async {
        let runner = ChangesGitRunner(.failure(.cancelled))
        #expect(await ChangesLoader(git: GitService(runner: runner)).load(folder: folder) == nil)
    }
}
