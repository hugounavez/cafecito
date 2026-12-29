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
        #expect(text([call, start, tool]).subtitle == "Running, 1 tool call, inferred")
        #expect(text([call, start, tool, stop]).subtitle == "Finished in 4.2 s, 1 tool call, result returned, inferred")
        #expect(text([start]).title == "Subagent started, linked: no")
        #expect(text([stop]).title == "Subagent stopped, linked: no")
    }

    @Test func `a confirmed delegation has no link label and an unmatched one says so`() throws {
        let call = ActivityEvent(timestamp: date(1), kind: .toolStarted, sessionID: "s", toolName: "Agent", toolUseID: "c")
        let start = ActivityEvent(timestamp: date(2), kind: .subagentStarted, sessionID: "s", agentID: "a", agentType: "explorer")
        let done = ActivityEvent(
            timestamp: date(3), kind: .toolFinished, sessionID: "s", toolName: "Agent", toolUseID: "c", spawnedAgentID: "a",
        )
        let stop = ActivityEvent(timestamp: date(4), kind: .subagentStopped, sessionID: "s", agentID: "a")
        var confirmed = ActivityFeed()
        confirmed.apply(contentsOf: [call, start, done, stop])
        #expect(FeedRowText(confirmed.rows[0]).subtitle == "Finished in 2.0 s, 0 tool calls, result returned")
        var alone = ActivityFeed()
        alone.apply(call)
        #expect(FeedRowText(alone.rows[0]).subtitle == "Running, 0 tool calls, not linked")
    }

    @Test func `a child row names its lane and depth`() {
        let content = ActivityFeed.Row.Content.event(ActivityEvent(timestamp: date(0), kind: .turnFinished))
        let child = FeedRowText(content, laneDepth: 2, laneLabel: "explorer")
        #expect(child.laneCaption == "explorer")
        #expect(child.visibleDepth == 2)
        #expect(child.accessibilityLabel == "Subagent lane 2, explorer, Turn finished")
        #expect(FeedRowText(content, laneDepth: 1, laneLabel: nil).laneCaption == "Subagent")
        #expect(FeedRowText(content, laneDepth: 1, laneLabel: "").laneCaption == "Subagent")
    }

    @Test func `a main row has no lane and deep lanes are capped`() {
        let content = ActivityFeed.Row.Content.event(ActivityEvent(timestamp: date(0), kind: .turnFinished))
        let main = FeedRowText(content, laneDepth: 0, laneLabel: "ignored")
        #expect(main.laneCaption == nil)
        #expect(main.visibleDepth == 0)
        #expect(main.accessibilityLabel == "Turn finished")
        #expect(FeedRowText(content, laneDepth: 9, laneLabel: "x").visibleDepth == FeedRowText.maxVisibleDepth)
        #expect(FeedRowText(content, laneDepth: -1).visibleDepth == 0)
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
