import CafecitoCore
import CafecitoData
import Foundation
import Testing

struct ProcessGitRunnerTests {
    @Test func `captures arguments working directory and environment`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("""
            printf '%s\n' "$@" "$PWD" "$LC_ALL" "$GIT_TERMINAL_PROMPT" "$GIT_OPTIONAL_LOCKS"
            printf 'warning' >&2
            """, in: folder)
            let output = try await ProcessGitRunner(executable: executable).run(["one", "two words"], in: folder)
            let lines = output.standardOutput.split(separator: "\n")
            #expect(output.status == 0)
            #expect(output.standardError == "warning")
            try #require(lines.count == 6)
            #expect(Array(lines.prefix(2)) == ["one", "two words"])
            let actualFolder = try FileManager.default.attributesOfItem(atPath: String(lines[2]))
            let expectedFolder = try FileManager.default.attributesOfItem(atPath: folder.path)
            #expect(actualFolder[.systemFileNumber] as? NSNumber == expectedFolder[.systemFileNumber] as? NSNumber)
            #expect(actualFolder[.systemNumber] as? NSNumber == expectedFolder[.systemNumber] as? NSNumber)
            #expect(Array(lines.suffix(3)) == ["C", "0", "0"])
        }
    }

    @Test func `returns nonzero exit and stderr`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("echo failure >&2; exit 7", in: folder)
            let output = try await ProcessGitRunner(executable: executable).run([], in: folder)
            #expect(output == GitOutput(status: 7, standardOutput: "", standardError: "failure\n"))
        }
    }

    @Test func `reports missing executable`() async throws {
        try await withTemporaryDirectory { folder in
            let runner = ProcessGitRunner(executable: folder.appending(path: "missing"))
            await #expect(throws: GitError.gitNotInstalled) {
                try await runner.run([], in: folder)
            }
        }
    }

    @Test func `reports missing folder`() async throws {
        try await withTemporaryDirectory { directory in
            let folder = directory.appending(path: "missing")
            let runner = ProcessGitRunner(executable: URL(filePath: "/bin/echo"))
            await #expect(throws: GitError.folderUnavailable(folder: folder.path)) {
                try await runner.run([], in: folder)
            }
        }
    }

    @Test func `times out and terminates a sleeping process`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("exec /bin/sleep 10", in: folder)
            let runner = ProcessGitRunner(executable: executable, timeout: .milliseconds(300))
            let start = ContinuousClock.now
            await #expect(throws: GitError.timedOut(seconds: 1)) {
                try await runner.run([], in: folder)
            }
            #expect(ContinuousClock.now - start < .seconds(3))
        }
    }

    @Test func `cancellation stops a running process`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("exec /bin/sleep 10", in: folder)
            let runner = ProcessGitRunner(executable: executable)
            let task = Task { try await runner.run([], in: folder) }
            try await Task.sleep(for: .milliseconds(100))
            let start = ContinuousClock.now
            task.cancel()
            await #expect(throws: GitError.cancelled) {
                try await task.value
            }
            #expect(ContinuousClock.now - start < .seconds(3))
        }
    }

    @Test func `recognizes missing developer tools`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("echo 'xcode-select: error: developer tools missing' >&2; exit 1", in: folder)
            await #expect(throws: GitError.gitNotInstalled) {
                try await ProcessGitRunner(executable: executable).run([], in: folder)
            }
        }
    }

    private func script(_ body: String, in folder: URL) throws -> URL {
        let executable = folder.appending(path: "command")
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        return executable
    }
}
