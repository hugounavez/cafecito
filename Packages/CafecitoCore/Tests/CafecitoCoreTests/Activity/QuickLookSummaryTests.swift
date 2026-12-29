import CafecitoCore
import Foundation
import Testing

@Suite("QuickLookSummary")
struct QuickLookSummaryTests {
    @Test func `empty state`() {
        let summary = summarize([])
        #expect(summary.tabName == "Tab")
        #expect(summary.folder == nil)
        #expect(summary.state == .noSession)
        #expect(summary.currentAction == nil)
        #expect(summary.lines.isEmpty)
        #expect(summary.emptyMessage == "No activity yet.")
        #expect(summary.changedFileCount == 0)
        #expect(summary.elapsed == nil)
        #expect(summary.elapsedText == nil)
        #expect(summary.accessibilityLabel == "Tab, 0 changed files, 0 lines.")
    }

    @Test func `shows the newest rows first and caps the list`() {
        let events = (0 ..< 12).map {
            ActivityEvent(timestamp: date(Double($0)), kind: .unknown("event \($0)"))
        }
        let summary = summarize(events)
        #expect(summary.lines.count == QuickLookSummary.maxLines)
        #expect(summary.lines.map(\.id) == Array((4 ..< 12).reversed()))
        #expect(summary.lines.map(\.title) == (4 ..< 12).reversed().map { "Unknown event: event \($0)" })
        #expect(summary.lines.map(\.timestamp) == (4 ..< 12).reversed().map { date(Double($0)) })
        #expect(summary.emptyMessage == nil)
    }

    @Test func `truncates whole characters and keeps the first line`() {
        let text = String(repeating: "👩🏽‍💻", count: 100)
        let expected = String(text.prefix(79)) + "…"
        let summary = summarize(
            [ActivityEvent(timestamp: date(0), kind: .toolStarted, toolName: text, toolUseID: "a")],
            tabName: "  \(text)\nignored",
            card: AgentCard(state: .working, latestAction: text),
        )
        #expect(summary.tabName == expected)
        #expect(summary.currentAction == expected)
        #expect(summary.lines.first?.title == expected)
        #expect(summary.lines.first?.accessibilityLabel == "\(expected), Running")
        #expect(QuickLookSummary.truncated("  first  \r\nsecond") == "first")
        #expect(QuickLookSummary.truncated("abc", limit: 3) == "abc")
        #expect(QuickLookSummary.truncated("abc", limit: 1) == "…")
        #expect(QuickLookSummary.truncated("abc", limit: 0) == "")
    }

    @Test func `shows only feed text and flags a failed call`() {
        let secrets = ActivityEvent.Detail(
            command: "secret-command",
            error: "secret-error",
            paths: ["/secret-path"],
            prompt: "secret-prompt",
            result: "secret-result",
        )
        let summary = summarize([
            ActivityEvent(timestamp: date(0), kind: .promptSubmitted, detail: secrets),
            ActivityEvent(timestamp: date(1), kind: .toolStarted, toolName: "Bash", toolUseID: "a", detail: secrets),
            ActivityEvent(timestamp: date(3), kind: .toolFailed, toolName: "Bash", toolUseID: "a", detail: secrets),
        ])
        #expect(summary.lines.map(\.title) == ["Bash", "Prompt submitted"])
        #expect(summary.lines.map(\.detail) == ["Failed in 2.0 s", nil])
        #expect(summary.lines.map(\.isFailure) == [true, false])
        #expect(summary.lines.map(\.timestamp) == [date(1), date(0)])
        #expect(summary.lines.map(\.accessibilityLabel) == ["Bash, Failed in 2.0 s", "Prompt submitted"])
        #expect(!summary.accessibilityLabel.contains("secret"))
    }

    @Test func `counts distinct editing paths across all rows`() {
        let events = [
            tool(.toolFinished, name: "Edit", id: "a", paths: ["a", "a"]),
            tool(.toolFinished, name: "Edit", id: "b", paths: ["a"]),
            tool(.toolFailed, name: "Edit", id: "c", paths: ["failed"]),
            tool(.toolFinished, name: "Read", id: "d", paths: ["read"]),
            tool(.toolFinished, name: "Write", id: "e", paths: ["b"]),
            tool(.toolFinished, name: "MultiEdit", id: "f", paths: ["c", "b"]),
            tool(.toolStarted, name: "NotebookEdit", id: "g", paths: ["d"]),
            tool(.toolFinished, name: "Agent", id: "h", paths: ["delegated"]),
        ] + (0 ..< 8).map { _ in ActivityEvent(timestamp: date(0), kind: .turnFinished) }
        let summary = summarize(events)
        #expect(summary.changedFileCount == 3)
        #expect(summary.accessibilityLabel.contains("3 changed files"))
    }

    @Test func `elapsed uses the latest prompt and the card state`() {
        let events = [
            ActivityEvent(timestamp: date(0), kind: .sessionStarted),
            ActivityEvent(timestamp: date(10), kind: .promptSubmitted),
            ActivityEvent(timestamp: date(20), kind: .promptSubmitted),
        ]
        for state in [AgentCard.State.working, .waiting] {
            let summary = summarize(events, card: AgentCard(state: state, lastEventAt: date(30)))
            #expect(summary.elapsed == 80)
            #expect(summary.elapsedText == "1 min 20 s")
        }
        let done = summarize(events, card: AgentCard(state: .done, lastEventAt: date(30)))
        #expect(done.elapsed == 10)
        #expect(done.elapsedText == "10 s")
        #expect(summarize(events, card: AgentCard(state: .done)).elapsed == nil)
        #expect(summarize(events, card: AgentCard(state: .done, lastEventAt: date(5))).elapsed == 0)
    }

    @Test func `elapsed falls back to session start and is nil without either start`() {
        let card = AgentCard(state: .working)
        #expect(summarize([ActivityEvent(timestamp: date(10), kind: .sessionStarted)], card: card).elapsed == 90)
        #expect(summarize([ActivityEvent(timestamp: date(10), kind: .notification)], card: card).elapsed == nil)
    }

    @Test func `preserves current action and includes summary fields in the label`() {
        let summary = summarize(
            [ActivityEvent(timestamp: date(0), kind: .promptSubmitted)],
            tabName: "Editor",
            folder: "Project",
            card: AgentCard(state: .working, latestAction: "Reading"),
        )
        #expect(summary.currentAction == "Reading")
        #expect(summary.folder == "Project")
        #expect(summary.state == .working)
        #expect(summary.accessibilityLabel == "Editor, Project, Reading, 0 changed files, 1 line.")
    }

    @Test func `timestamps delegation rows and leaves quiet rows undated`() {
        let summary = summarize([
            ActivityEvent(timestamp: date(0), kind: .toolStarted, toolName: "Agent", toolUseID: "a"),
            ActivityEvent(timestamp: date(200), kind: .notification),
        ])
        #expect(summary.lines.map(\.timestamp) == [date(200), nil, date(0)])
        #expect(summary.lines.map(\.title) == ["Notification", "No events for 3 min 20 s", "Subagent"])
    }

    @Test func `labels a single changed file in the singular and skips running edits`() {
        let summary = summarize([
            tool(.toolFinished, name: "Edit", id: "a", paths: ["a"]),
            tool(.toolStarted, name: "Write", id: "b", paths: ["b"]),
        ])
        #expect(summary.changedFileCount == 1)
        #expect(summary.accessibilityLabel.contains("1 changed file,"))
    }

    @Test func `latest session start wins over an older prompt`() {
        let events = [
            ActivityEvent(timestamp: date(10), kind: .promptSubmitted),
            ActivityEvent(timestamp: date(50), kind: .sessionStarted),
        ]
        #expect(summarize(events, card: AgentCard(state: .working)).elapsed == 50)
    }

    @Test func `truncation skips leading blank lines and trims after the cut`() {
        #expect(QuickLookSummary.truncated("\n\nreal") == "real")
        #expect(QuickLookSummary.truncated("abc def", limit: 5) == "abc…")
    }

    private func summarize(
        _ events: [ActivityEvent],
        tabName: String = "Tab",
        folder: String? = nil,
        card: AgentCard = .empty,
    ) -> QuickLookSummary {
        var feed = ActivityFeed()
        feed.apply(contentsOf: events)
        return QuickLookSummary(tabName: tabName, folder: folder, card: card, rows: feed.rows, now: date(100))
    }

    private func tool(_ kind: ActivityEvent.Kind, name: String, id: String, paths: [String]) -> ActivityEvent {
        ActivityEvent(timestamp: date(0), kind: kind, toolName: name, toolUseID: id, detail: .init(paths: paths))
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }
}
