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

    @Test func `sets noninteractive environment and applies overrides last`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("""
            printf '<%s>\n' "$GIT_PAGER" "$PAGER" "$GIT_EDITOR" "$GIT_SEQUENCE_EDITOR" "$GIT_DIR" "$GIT_WORK_TREE" "$GIT_INDEX_FILE" "$GIT_PREFIX" "$FOO"
            """, in: folder)
            let runner = ProcessGitRunner(executable: executable, environment: ["FOO": "bar", "PAGER": "custom"])
            let output = try await runner.run([], in: folder)
            #expect(output.standardOutput == "<cat>\n<custom>\n<true>\n<true>\n<>\n<>\n<>\n<>\n<bar>\n")
        }
    }

    @Test func `stops a process exceeding stdout limit before it exits`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("yes | head -c 100000; exec /bin/sleep 10", in: folder)
            let runner = ProcessGitRunner(executable: executable, timeout: .seconds(20), outputLimit: 1000)
            let start = ContinuousClock.now
            await #expect(throws: GitError.outputTooLarge(limit: 1000)) {
                try await runner.run([], in: folder)
            }
            #expect(ContinuousClock.now - start < .seconds(3))
        }
    }

    @Test func `rejects oversized stderr even if process exits quickly`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("yes | head -c 100000 >&2", in: folder)
            let runner = ProcessGitRunner(executable: executable, outputLimit: 1000)
            await #expect(throws: GitError.outputTooLarge(limit: 1000)) {
                try await runner.run([], in: folder)
            }
        }
    }

    @Test func `preserves invalid stdout bytes alongside replacement characters`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("printf '\\377'; printf '\\377' >&2", in: folder)
            let output = try await ProcessGitRunner(executable: executable).run([], in: folder)
            #expect(output == GitOutput(status: 0, standardOutput: "\u{FFFD}", standardError: "\u{FFFD}", standardOutputData: Data([0xff])))
        }
    }

    @Test func `reports termination by a signal as a failure`() async throws {
        try await withTemporaryDirectory { folder in
            let executable = try script("kill -HUP $$", in: folder)
            let runner = ProcessGitRunner(executable: executable)
            await #expect(throws: GitError.failed(status: 1, message: "Git was terminated by signal 1.")) {
                try await runner.run([], in: folder)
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
