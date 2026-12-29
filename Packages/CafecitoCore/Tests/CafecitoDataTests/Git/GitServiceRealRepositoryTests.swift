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
struct GitServiceRealRepositoryTests {
    private let bigArguments = [
        "-c",
        "alias.big=!sh -c 'yes 0123456789 | head -c 1500000; yes error | head -c 300000 >&2'",
        "big",
    ]

    @Test func `reads branch and NUL delimited status`() async throws {
        try await withRepository { folder, service in
            try Data("tracked\n".utf8).write(to: folder.appending(path: "tracked.txt"))
            _ = try await service.run(["add", "tracked.txt"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial commit"], in: folder)
            let branch = try await service.run(["branch", "--show-current"], in: folder)
            #expect(branch.standardOutput == "main\n")

            try Data().write(to: folder.appending(path: "new.txt"))
            let status = try await service.run(["status", "--porcelain=v1", "-z"], in: folder)
            #expect(status.standardOutput == "?? new.txt\0")
        }
    }

    @Test func `loads staged unstaged and untracked files from a nested folder`() async throws {
        try await withRepository { folder, service in
            let tracked = folder.appending(path: "tracked.txt")
            try Data("original".utf8).write(to: tracked)
            _ = try await service.run(["add", "tracked.txt"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial commit"], in: folder)
            try Data("modified".utf8).write(to: tracked)
            try Data().write(to: folder.appending(path: "staged.txt"))
            _ = try await service.run(["add", "staged.txt"], in: folder)
            try Data().write(to: folder.appending(path: "untracked.txt"))
            let nested = folder.appending(path: "nested")
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
            let result = await ChangesLoader(git: service).load(folder: nested)
            guard case .loaded(let model) = result else {
                Issue.record("Expected loaded changes")
                return
            }
            #expect(model.sections.map(\.section) == [.staged, .unstaged, .untracked])
            #expect(model.sections.flatMap(\.rows).map(\.displayPath) == ["staged.txt", "tracked.txt", "untracked.txt"])
        }
    }

    @Test func `recognizes a plain directory outside a repository`() async throws {
        try await withTemporaryDirectory { directory in
            let folder = directory.appending(path: "plain")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            var environment = isolatedEnvironment(in: directory)
            environment["GIT_CEILING_DIRECTORIES"] = directory.resolvingSymlinksInPath().path
            let service = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: environment))
            await #expect(throws: GitError.notARepository(folder: folder.path)) {
                try await service.run(["status"], in: folder)
            }
        }
    }

    @Test func `captures large stdout and stderr together`() async throws {
        try await withRepository { folder, service in
            let output = try await service.run(bigArguments, in: folder)
            #expect(output.standardOutput.utf8.count == 1_500_000)
            #expect(output.standardError.utf8.count == 300_000)
        }
    }

    @Test func `times out quickly`() async throws {
        try await withRepository { folder, _ in
            let runner = ProcessGitRunner(timeout: .milliseconds(300), environment: isolatedEnvironment(in: folder))
            let service = GitService(runner: runner)
            let start = ContinuousClock.now
            await #expect(throws: GitError.timedOut(seconds: 1)) {
                try await service.run(["-c", "alias.pause=!sleep 10", "pause"], in: folder)
            }
            #expect(ContinuousClock.now - start < .seconds(3))
        }
    }

    @Test func `cancels quickly`() async throws {
        try await withRepository { folder, service in
            let task = Task { try await service.run(["-c", "alias.pause=!sleep 10", "pause"], in: folder) }
            try await Task.sleep(for: .milliseconds(100))
            let start = ContinuousClock.now
            task.cancel()
            await #expect(throws: GitError.cancelled) {
                try await task.value
            }
            #expect(ContinuousClock.now - start < .seconds(3))
        }
    }

    @Test func `caps output from real git`() async throws {
        try await withRepository { folder, _ in
            let runner = ProcessGitRunner(timeout: .seconds(20), outputLimit: 100_000, environment: isolatedEnvironment(in: folder))
            let service = GitService(runner: runner)
            await #expect(throws: GitError.outputTooLarge(limit: 100_000)) {
                try await service.run(bigArguments, in: folder)
            }
        }
    }

    private func isolatedEnvironment(in folder: URL) -> [String: String] {
        [
            "HOME": folder.path,
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_TRACE": "0",
            "GIT_TRACE2": "0",
        ]
    }

    private func withRepository(_ body: (URL, GitService) async throws -> Void) async throws {
        try await withTemporaryDirectory { folder in
            let runner = ProcessGitRunner(timeout: .seconds(20), environment: isolatedEnvironment(in: folder))
            let service = GitService(runner: runner)
            _ = try await service.run(["init", "--template=", "-b", "main"], in: folder)
            _ = try await service.run(["config", "user.name", "Test"], in: folder)
            _ = try await service.run(["config", "user.email", "test@example.com"], in: folder)
            _ = try await service.run(["config", "commit.gpgsign", "false"], in: folder)
            try await body(folder, service)
        }
    }
}
