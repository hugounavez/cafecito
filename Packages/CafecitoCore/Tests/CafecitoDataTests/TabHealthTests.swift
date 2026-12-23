import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@MainActor
@Suite("Tab health", .timeLimit(.minutes(1)))
struct TabHealthTests {
    private let start = Date(timeIntervalSince1970: 5000)

    @Test func `is healthy with a recorder, a writable file and a capture mode`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))

            #expect(activity.health(at: start).reasons.isEmpty)
        }
    }

    @Test func `reports a recorder that is missing from the app`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: nil)

            #expect(activity.health(at: start).reasons == [.recorderMissing])
        }
    }

    @Test func `reports an event file that cannot be written`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))
            let file = activity.eventFile
            try FileManager.default.setAttributes([.posixPermissions: 0o400], ofItemAtPath: file.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }

            #expect(activity.health(at: start).reasons == [.eventFileNotWritable])
        }
    }

    @Test func `does not mind an event file that is not created yet`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))
            try FileManager.default.removeItem(at: activity.eventFile)

            #expect(activity.health(at: start).reasons.isEmpty)
        }
    }

    @Test func `reports no event once claude has run past the grace period`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))

            activity.noteClaude(running: true, at: start)
            #expect(activity.health(at: start + 5).reasons.isEmpty)
            #expect(activity.health(at: start + 30).reasons == [.noEventSinceClaudeStarted(30)])

            activity.noteClaude(running: true, at: start + 20)
            #expect(activity.health(at: start + 30).reasons == [.noEventSinceClaudeStarted(30)])

            activity.noteClaude(running: false, at: start + 31)
            #expect(activity.health(at: start + 40).reasons.isEmpty)
        }
    }

    @Test func `accepts the events that arrive after claude starts`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))
            activity.start()
            activity.noteClaude(running: true, at: Date(timeIntervalSince1970: 0))

            try appendRaw(#"{"kind":"session_started","timestamp":10}"# + "\n", to: activity.eventFile)
            try await wait { activity.status == .idle }

            #expect(activity.health(at: Date(timeIntervalSince1970: 600)).reasons.isEmpty)
        }
    }

    @Test func `counts unreadable lines`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))
            activity.start()

            try appendRaw("oops\n", to: activity.eventFile)
            try await wait { !activity.health(at: start).reasons.isEmpty }

            #expect(activity.health(at: start).reasons == [.unreadableLines(1)])
        }
    }

    @Test func `sees a claude process below the shell`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))
            let script = directory.appending(path: "claude")
            try FileManager.default.copyItem(at: URL(filePath: "/bin/sleep"), to: script)
            let process = Process()
            process.executableURL = script
            process.arguments = ["30"]
            try process.run()
            defer {
                process.terminate()
                process.waitUntilExit()
            }

            activity.watchClaude(processID: { getpid() }, every: .milliseconds(10))
            try await wait { activity.health(at: Date.now + 60).reasons.contains { $0.severity == .warning } }

            process.terminate()
            process.waitUntilExit()
            try await wait { activity.health(at: Date.now + 60).reasons.isEmpty }
        }
    }

    @Test func `finds a descendant by name`() throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["30"]
        try process.run()
        defer {
            process.terminate()
            process.waitUntilExit()
        }

        #expect(ProcessTree.hasDescendant(named: "sleep", below: getpid()))
        #expect(!ProcessTree.hasDescendant(named: "no-such-process", below: getpid()))
        #expect(!ProcessTree.hasDescendant(named: "sleep", below: 0))
    }

    @Test func `reports a hook failure until its file disappears`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(in: directory, recorder: URL(filePath: "/bin/sh"))
            let file = activity.eventFile.deletingPathExtension().appendingPathExtension("failure")
            try Data("  disk full  \nignored".utf8).write(to: file)
            #expect(activity.health(at: start).visibleReasons == [.hookWriteFailed("disk full")])
            try FileManager.default.removeItem(at: file)
            #expect(activity.health(at: start).visibleReasons.isEmpty)
            activity.notePython(available: false)
            #expect(activity.health(at: start).visibleReasons == [.pythonMissing])
        }
    }

    private func makeActivity(in directory: URL, recorder: URL?) -> TabActivity {
        let file = directory.appending(path: "tab.jsonl")
        FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        let activity = TabActivity(
            id: UUID(),
            poller: EventFilePoller(url: file),
            captureModeFiles: CaptureModeFiles(),
            defaultCaptureMode: .metadataOnly,
            recorder: recorder,
            shellEnvironment: [],
            pacer: PollPacer.fast(),
        )
        activity.applyCaptureMode()
        return activity
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0 ..< 300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}
