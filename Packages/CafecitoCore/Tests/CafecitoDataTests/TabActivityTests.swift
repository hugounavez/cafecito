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
            let fileManager = SwitchableFileManager()
            fileManager.refusesPermissions = true
            let activity = TabActivity(
                id: UUID(),
                poller: EventFilePoller(url: url),
                captureModeFiles: CaptureModeFiles(fileManager: fileManager),
                defaultCaptureMode: .full,
                shellEnvironment: [],
                pacer: PollPacer.fast(),
            )
            activity.applyCaptureMode()
            activity.start()
            try appendRaw(line("tool_started"), to: url)
            try await wait { activity.status == .running }

            fileManager.refusesPermissions = false
            activity.retryCaptureMode()

            #expect(activity.status == .unknown)
            try appendRaw(line("turn_finished"), to: url)
            try await wait { activity.status == .idle }

            activity.retryCaptureMode()
            #expect(activity.status == .idle)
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

    @Test func `builds the feed from followed events`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            try appendRaw(line("session_started") + line("turn_finished"), to: url)
            let activity = makeActivity(url)
            activity.start()
            try await wait { activity.feed.rows.count == 2 }

            try appendRaw(line("notification"), to: url)
            try await wait { activity.feed.rows.count == 3 }
            #expect(activity.feed.rows.map(\.content) == [
                .event(makeEvent(.sessionStarted, at: 1)),
                .event(makeEvent(.turnFinished, at: 1)),
                .event(makeEvent(.notification, at: 1)),
            ])
        }
    }

    @Test func `projects the card from followed events and clears it with the data`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            let activity = makeActivity(url)
            #expect(activity.card == .empty)
            activity.start()

            try appendRaw(line("session_started") + line("turn_finished"), to: url)
            try await wait { activity.card.state == .done }

            try FileManager.default.removeItem(at: url)
            try await wait { activity.card == .empty }
        }
    }

    @Test func `empties the feed when the data is deleted and keeps the status`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            try appendRaw("oops\n" + line("session_started"), to: url)
            let activity = makeActivity(url)
            activity.start()
            try await wait { activity.feed.rows.count == 1 }
            let oldID = activity.feed.rows.first?.id

            try FileManager.default.removeItem(at: url)
            try await wait { activity.feed.rows.isEmpty }
            #expect(activity.skippedLinesWarning == nil)
            #expect(activity.status == .idle)

            try appendRaw(line("tool_started"), to: url)
            try await wait { activity.status == .running }
            try appendRaw(line("notification"), to: url)
            try await wait { activity.feed.rows.count == 1 }
            #expect(activity.feed.rows.first?.id != oldID)
        }
    }

    @Test func `rebuilds the feed once when the file is replaced`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            try appendRaw("oops\n" + line("session_started"), to: url)
            let activity = makeActivity(url)
            activity.start()
            try await wait { activity.feed.rows.count == 1 }

            let replacement = directory.appending(path: "new.jsonl")
            try appendRaw("oops\n" + line("session_started") + line("turn_finished"), to: replacement)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: replacement)

            try await wait { activity.feed.rows.count == 2 }
            #expect(activity.skippedLinesWarning == "1 unreadable activity line skipped")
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
            pacer: PollPacer.fast(),
        )
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0 ..< 300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}
