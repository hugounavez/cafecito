import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@MainActor
@Suite("TabActivity", .timeLimit(.minutes(1)))
struct TabActivityTests {
    @Test func `follows events as they are appended`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            let activity = makeActivity(url)
            activity.start()

            try appendRaw(line("session_started"), to: url)
            try await wait { activity.status == .idle }
            try appendRaw(line("tool_started"), to: url)
            try await wait { activity.status == .running }
        }
    }

    @Test func `keeps the status and a running total when lines cannot be read`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            let activity = makeActivity(url)
            activity.start()
            #expect(activity.skippedLinesWarning == nil)

            try appendRaw("oops\n" + line("tool_started"), to: url)
            try await wait { activity.skippedLinesWarning == "1 unreadable activity line skipped" }
            try appendRaw("oops\n" + line("tool_failed"), to: url)
            try await wait { activity.skippedLinesWarning == "2 unreadable activity lines skipped" }

            try await wait { activity.status == .failed }
            #expect(activity.failure == nil)
        }
    }

    @Test func `reports why following stopped`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeActivity(directory)
            activity.start()

            try await wait { activity.failure?.hasPrefix("Activity stopped") == true }
        }
    }

    @Test func `starting again does not replay the file`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            try appendRaw("oops\n" + line("tool_started"), to: url)
            let activity = makeActivity(url)
            activity.start()
            try await wait { activity.status == .running }

            activity.start()
            try await Task.sleep(for: .milliseconds(60))

            #expect(activity.status == .running)
            #expect(activity.skippedLinesWarning == "1 unreadable activity line skipped")
        }
    }

    @Test func `forgets the status once capture resumes`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            let activity = makeActivity(url)
            activity.applyCaptureMode()
            activity.start()
            try appendRaw(line("tool_started"), to: url)
            try await wait { activity.status == .running }

            activity.captureModeOverride = .full
            #expect(activity.status == .running)
            activity.captureModeOverride = .off
            #expect(activity.status == .running)
            activity.captureModeOverride = .metadataOnly

            #expect(activity.status == .unknown)
            try appendRaw(line("turn_finished"), to: url)
            try await wait { activity.status == .idle }
        }
    }

    @Test func `stops following when the tab releases it`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            var activity: TabActivity? = makeActivity(url)
            weak let released = activity
            activity?.start()
            try await Task.sleep(for: .milliseconds(30))

            activity = nil

            try await wait { released == nil }
        }
    }

    private func line(_ kind: String) -> String {
        #"{"kind":"\#(kind)","timestamp":1}"# + "\n"
    }

    private func makeActivity(_ url: URL) -> TabActivity {
        TabActivity(
            id: UUID(),
            poller: EventFilePoller(url: url),
            captureModeFiles: CaptureModeFiles(),
            defaultCaptureMode: .metadataOnly,
            shellEnvironment: [],
            interval: .milliseconds(10),
        )
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0 ..< 300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}
