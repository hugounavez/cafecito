import CafecitoCore
import CafecitoData
import Foundation
import Testing

private actor ServiceGitRunner: GitRunner {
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

struct GitServiceTests {
    @Test func `passes fixed options and returns successful output`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 0, standardOutput: "main\n", standardError: "warning")
            let runner = ServiceGitRunner(.success(output))
            let result = try await GitService(runner: runner).run(["branch", "--show-current"], in: folder)
            #expect(result == output)
            #expect(await runner.arguments == ["--no-pager", "--no-optional-locks", "-c", "color.ui=false", "branch", "--show-current"])
            #expect(await runner.folder == folder)
        }
    }

    @Test func `accepts additional allowed statuses`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 1, standardOutput: "", standardError: "")
            let service = GitService(runner: ServiceGitRunner(.success(output)))
            let result = try await service.run(["diff", "--exit-code"], in: folder, allowedStatuses: [0, 1])
            #expect(result == output)
        }
    }

    @Test func `maps failed status and stderr`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 7, standardOutput: "", standardError: "failure\n")
            let service = GitService(runner: ServiceGitRunner(.success(output)))
            await #expect(throws: GitError.failed(status: 7, message: "failure\n")) {
                try await service.run(["status"], in: folder)
            }
        }
    }

    @Test func `recognizes non repository folders`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 128, standardOutput: "", standardError: "fatal: not a git repository")
            let service = GitService(runner: ServiceGitRunner(.success(output)))
            await #expect(throws: GitError.notARepository(folder: folder.path)) {
                try await service.run(["status"], in: folder)
            }
        }
    }

    @Test(arguments: [
        GitError.gitNotInstalled,
        .timedOut(seconds: 10),
        .cancelled,
        .outputTooLarge(limit: 1000),
    ])
    func `propagates runner errors`(error: GitError) async throws {
        try await withTemporaryDirectory { folder in
            let service = GitService(runner: ServiceGitRunner(.failure(error)))
            await #expect(throws: error) {
                try await service.run(["status"], in: folder)
            }
        }
    }

    @Test func `reports a failure with empty stderr`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 128, standardOutput: "", standardError: "")
            let service = GitService(runner: ServiceGitRunner(.success(output)))
            await #expect(throws: GitError.failed(status: 128, message: "")) {
                try await service.run(["status"], in: folder)
            }
        }
    }

    @Test func `rejects a status outside the allowed set`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 2, standardOutput: "", standardError: "boom")
            let service = GitService(runner: ServiceGitRunner(.success(output)))
            await #expect(throws: GitError.failed(status: 2, message: "boom")) {
                try await service.run(["status"], in: folder, allowedStatuses: [0, 1])
            }
        }
    }

    @Test func `keeps a successful result that mentions a repository in stderr`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 0, standardOutput: "", standardError: "fatal: not a git repository")
            let service = GitService(runner: ServiceGitRunner(.success(output)))
            let result = try await service.run(["status"], in: folder)
            #expect(result == output)
        }
    }

    @Test func `does not treat other failures mentioning a repository as not a repository`() async throws {
        try await withTemporaryDirectory { folder in
            let output = GitOutput(status: 1, standardOutput: "", standardError: "hook says: not a git repository")
            let service = GitService(runner: ServiceGitRunner(.success(output)))
            await #expect(throws: GitError.failed(status: 1, message: "hook says: not a git repository")) {
                try await service.run(["status"], in: folder)
            }
        }
    }
}
