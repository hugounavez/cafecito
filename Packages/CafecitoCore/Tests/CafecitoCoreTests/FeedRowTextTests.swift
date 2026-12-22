import CafecitoCore
import Foundation
import Testing

@Suite("FeedRowText")
struct FeedRowTextTests {
    @Test(arguments: [
        (ActivityEvent.Kind.compactionStarted, "Compaction started"),
        (.notification, "Notification"),
        (.permissionRequested, "Permission requested"),
        (.promptSubmitted, "Prompt submitted"),
        (.sessionEnded, "Session ended"),
        (.sessionStarted, "Session started"),
        (.turnFinished, "Turn finished"),
        (.unknown("later"), "Unknown event: later"),
    ])
    func `names each event`(kind: ActivityEvent.Kind, title: String) {
        let text = FeedRowText(.event(ActivityEvent(timestamp: date(0), kind: kind)))
        #expect(text.title == title)
        #expect(text.subtitle == nil)
    }

    @Test func `names the tool of a permission request and the type of a notification`() {
        let request = ActivityEvent(timestamp: date(0), kind: .permissionRequested, toolName: "Bash")
        let notification = ActivityEvent(timestamp: date(0), kind: .notification, notificationType: "idle_prompt")
        #expect(FeedRowText(.event(request)).title == "Permission requested for Bash")
        #expect(FeedRowText(.event(notification)).title == "Notification: idle prompt")
    }

    @Test func `shows no captured text`() {
        let detail = ActivityEvent.Detail(command: "secret", error: "secret", paths: ["secret"], prompt: "secret")
        let prompt = ActivityEvent(timestamp: date(0), kind: .promptSubmitted, detail: detail)
        let calls = ToolCalls.project([
            ActivityEvent(timestamp: date(0), kind: .toolFailed, toolName: "Bash", toolUseID: "a", detail: detail),
        ])
        for text in [FeedRowText(.event(prompt)), FeedRowText(.toolCall(calls.all[0]))] {
            #expect(!"\(text.title) \(text.subtitle ?? "")".contains("secret"))
        }
    }

    @Test func `a running tool call has no duration`() {
        #expect(toolText([event(.toolStarted, at: 0)]) == "Running")
    }

    @Test func `a finished call shows the reported duration`() {
        #expect(toolText([event(.toolStarted, at: 0), event(.toolFinished, at: 9, durationMS: 1250)]) == "Finished in 1.2 s")
    }

    @Test func `a failed call without a reported duration uses the time since its start`() {
        #expect(toolText([event(.toolStarted, at: 0), event(.toolFailed, at: 75)]) == "Failed in 1 min 15 s")
    }

    @Test func `a result without a start or a duration shows none`() {
        #expect(toolText([event(.toolFailed, at: 75)]) == "Failed")
    }

    @Test func `an interrupted call and a call without a result say so`() {
        #expect(toolText([event(.toolStarted, at: 0), event(.toolFailed, at: 2, isInterrupt: true)]) == "Interrupted in 2.0 s")
        #expect(toolText([event(.toolStarted, at: 0), event(.turnFinished, at: 2)]) == "No result")
    }

    @Test func `a tool call without a name is still named`() {
        let calls = ToolCalls.project([ActivityEvent(timestamp: date(0), kind: .toolStarted, toolUseID: "a")])
        #expect(FeedRowText(.toolCall(calls.all[0])).title == "Unknown tool")
    }

    @Test(arguments: [
        (-1000, "0 ms"), (0, "0 ms"), (120, "120 ms"), (999, "999 ms"), (1000, "1.0 s"), (9990, "9.9 s"),
        (10000, "10 s"), (59900, "59 s"), (60000, "1 min"), (192_000, "3 min 12 s"), (3_600_000, "1 h"),
        (3_930_000, "1 h 5 min"),
    ])
    func `formats a duration`(milliseconds: Int, expected: String) {
        let finished = event(.toolFinished, at: 0, durationMS: milliseconds)
        #expect(toolText([finished]) == "Finished in \(expected)")
    }

    @Test func `describes a quiet row`() {
        #expect(FeedRowText(.quiet(180)).title == "No events for 3 min")
    }

    @Test func `describes a delegation from its subagent`() {
        func text(_ events: [ActivityEvent]) -> FeedRowText {
            var feed = ActivityFeed()
            feed.apply(contentsOf: events)
            return FeedRowText(feed.rows[0].content)
        }
        let call = ActivityEvent(
            timestamp: date(1), kind: .toolStarted, sessionID: "s", toolName: "Agent", toolUseID: "c", spawnedAgentType: "explorer",
        )
        let start = ActivityEvent(timestamp: date(2), kind: .subagentStarted, sessionID: "s", agentID: "a", agentType: "explorer")
        let tool = ActivityEvent(timestamp: date(3), kind: .toolStarted, sessionID: "s", toolName: "Bash", toolUseID: "b", agentID: "a")
        let stop = ActivityEvent(timestamp: date(6.2), kind: .subagentStopped, sessionID: "s", agentID: "a")

        #expect(text([call]).title == "Subagent: explorer")
        #expect(text([call, start, tool]).subtitle == "Running, 1 tool call, linked by order")
        #expect(text([call, start, tool, stop]).subtitle == "Finished in 4.2 s, 1 tool call, linked by order")
        #expect(text([start]).title == "Subagent started, linked: no")
        #expect(text([stop]).title == "Subagent stopped, linked: no")
    }

    private func toolText(_ events: [ActivityEvent]) -> String? {
        FeedRowText(.toolCall(ToolCalls.project(events).all[0])).subtitle
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    private func event(
        _ kind: ActivityEvent.Kind,
        at seconds: TimeInterval,
        durationMS: Int? = nil,
        isInterrupt: Bool? = nil,
    ) -> ActivityEvent {
        ActivityEvent(
            timestamp: date(seconds),
            kind: kind,
            toolName: "Bash",
            toolUseID: "a",
            durationMS: durationMS,
            isInterrupt: isInterrupt,
        )
    }
}
