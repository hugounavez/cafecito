import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

private final class RecorderToken {}

@Suite("RecorderSelfTest", .timeLimit(.minutes(1)))
struct RecorderSelfTestTests {
    @Test func `passes with the real recorder`() async throws {
        try await withTemporaryDirectory { directory in
            let result = await RecorderSelfTest(temporaryDirectory: directory).run(recorder: recorder)

            #expect(result == .passed)
        }
    }

    @Test func `leaves nothing behind after a pass or a failure`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("echo broken >&2; exit 3", in: directory)
            let scratch = directory.appending(path: "scratch", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)

            _ = await RecorderSelfTest(temporaryDirectory: scratch).run(recorder: recorder)
            #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
            _ = await RecorderSelfTest(temporaryDirectory: scratch).run(recorder: script)
            #expect(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
        }
    }

    @Test func `never writes to the event directory of the app`() async throws {
        let standard = ActivityFiles.standardDirectory
        let before = (try? FileManager.default.contentsOfDirectory(atPath: standard.path)) ?? []

        _ = await RecorderSelfTest().run(recorder: recorder)

        #expect(((try? FileManager.default.contentsOfDirectory(atPath: standard.path)) ?? []) == before)
    }

    @Test func `reports a missing recorder`() async {
        #expect(await RecorderSelfTest().run(recorder: nil) == .failed(.recorderMissing))
        #expect(await RecorderSelfTest().run(recorder: URL(filePath: "/nonexistent/recorder")) == .failed(.recorderMissing))
    }

    @Test func `reports a recorder that cannot be run`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "recorder")
            try Data("#!/bin/sh\n".utf8).write(to: file)

            #expect(await RecorderSelfTest(temporaryDirectory: directory).run(recorder: file) == .failed(.recorderNotExecutable))
        }
    }

    @Test func `reports a recorder that fails with its explanation`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("echo cannot write the event >&2; exit 3", in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(recorder: script)

            #expect(result == .failed(.exited(status: 3, message: "cannot write the event")))
        }
    }

    @Test func `reports a recorder that finishes without writing an event`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("exit 0", in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(recorder: script)

            #expect(result == .failed(.noEventWritten))
        }
    }

    @Test func `reports an event that cannot be read back`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("echo garbage >> \"$CAFECITO_EVENT_FILE\"", in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(recorder: script)

            #expect(result == .failed(.noEventWritten))
        }
    }

    @Test func `reports an event that is not the one it sent`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("\"\(recorder.path)\" \"$1\" < /dev/null; \"\(recorder.path)\" \"$1\" < /dev/null", in: directory)

            let result = await RecorderSelfTest(temporaryDirectory: directory).run(recorder: script)

            #expect(result == .failed(.unexpectedEvent))
        }
    }

    @Test func `stops a recorder that does not finish`() async throws {
        try await withTemporaryDirectory { directory in
            let script = try makeScript("exec sleep 30", in: directory)

            let result = await RecorderSelfTest(timeout: .milliseconds(200), temporaryDirectory: directory).run(recorder: script)

            #expect(result == .failed(.timedOut))
        }
    }

    @Test func `inspects a recorder`() throws {
        #expect(CaptureHealth.RecorderState(inspecting: nil) == .missing)
        #expect(CaptureHealth.RecorderState(inspecting: recorder) == .ready)
    }

    private var recorder: URL {
        Bundle(for: RecorderToken.self).bundleURL
            .deletingLastPathComponent()
            .appending(path: "CafecitoRecorder", directoryHint: .notDirectory)
    }

    private func makeScript(_ body: String, in directory: URL) throws -> URL {
        let file = directory.appending(path: "script-\(UUID().uuidString)", directoryHint: .notDirectory)
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        return file
    }
}
