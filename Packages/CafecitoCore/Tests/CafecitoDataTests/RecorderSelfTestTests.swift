import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("RecorderSelfTest", .timeLimit(.minutes(1)))
struct RecorderSelfTestTests {
    private let path = LoginShellPath.fallback

    @Test func `passes with the real recorder`() async throws {
        try await withTemporaryDirectory { directory in
            let result = await RecorderSelfTest(temporaryDirectory: directory).run(script: try Self.script(), path: path)

            #expect(result == .passed)
        }
    }

    @Test func `leaves nothing behind after a pass or a failure`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("import sys; print(\"broken\", file=sys.stderr); sys.exit(3)", in: directory)
            let scratch = directory.appending(path: "scratch", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)

            #expect(await RecorderSelfTest(temporaryDirectory: scratch).run(script: try Self.script(), path: path) == .passed)
            #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
            let failure = await RecorderSelfTest(temporaryDirectory: scratch).run(script: script, path: path)
            guard case let .failed(.exited(status, message)) = failure else {
                Issue.record("Expected an exit failure, got \(failure)")
                return
            }
            #expect(status == 3)
            #expect(message.contains("broken"))
            #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
        }
    }

    @Test func `never writes to the event directory of the app`() async throws {
        let standard = ActivityFiles.standardDirectory
        let before = (try? FileManager.default.contentsOfDirectory(atPath: standard.path)) ?? []

        #expect(await RecorderSelfTest().run(script: try Self.script(), path: path) == .passed)

        #expect(((try? FileManager.default.contentsOfDirectory(atPath: standard.path)) ?? []) == before)
    }

    @Test func `reports a missing script`() async {
        #expect(await RecorderSelfTest().run(script: nil, path: path) == .failed(.scriptMissing))
        #expect(await RecorderSelfTest().run(script: URL(filePath: "/nonexistent/record.py"), path: path) == .failed(.scriptMissing))
    }

    @Test func `reports missing Python`() async throws {
        try await withTemporaryDirectory { directory in
            let result = await RecorderSelfTest().run(script: try Self.script(), path: directory.path)

            #expect(result == .failed(.pythonMissing))
        }
    }

    @Test func `reports a recorder that fails with its explanation`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("import sys; print(\"cannot write the event\", file=sys.stderr); sys.exit(3)", in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(script: script, path: path)

            guard case let .failed(.exited(status, message)) = result else {
                Issue.record("Expected an exit failure, got \(result)")
                return
            }
            #expect(status == 3)
            #expect(message.contains("cannot write the event"))
        }
    }

    @Test func `reports a recorder that finishes without writing an event`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("pass", in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(script: script, path: path)

            #expect(result == .failed(.noEventWritten))
        }
    }

    @Test func `reports an event that cannot be read back`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("import os; open(os.environ[\"CAFECITO_EVENT_FILE\"], \"a\").write(\"garbage\\n\")", in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(script: script, path: path)

            #expect(result == .failed(.noEventWritten))
        }
    }

    @Test func `reports an event that is not the one it sent`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("""
                import subprocess, sys
                subprocess.run([sys.executable, "-I", "\(try Self.script().path)", sys.argv[1]],
                               input=b'{"session_id":"unexpected"}', check=True)
                """, in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(script: script, path: path)

            #expect(result == .failed(.unexpectedEvent))
        }
    }

    @Test func `stops a recorder that does not finish`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("import time; time.sleep(30)", in: directory)

            let result = await RecorderSelfTest(timeout: .milliseconds(200), temporaryDirectory: directory).run(script: script, path: path)

            #expect(result == .failed(.timedOut))
        }
    }

    private static func script() throws -> URL {
        var directory = URL(filePath: #filePath).deletingLastPathComponent()
        while true {
            let candidate = directory.appending(path: "integrations/claude-code/hooks/record.py")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            let parent = directory.deletingLastPathComponent()
            guard parent.path != directory.path else {
                throw CocoaError(.fileNoSuchFile)
            }
            directory = parent
        }
    }

    private func makeScript(_ body: String, in directory: URL) throws -> URL {
        let file = directory.appending(path: "script-\(UUID().uuidString).py", directoryHint: .notDirectory)
        try Data("\(body)\n".utf8).write(to: file)
        return file
    }
}
