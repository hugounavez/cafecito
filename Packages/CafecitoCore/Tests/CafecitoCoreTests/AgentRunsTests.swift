@testable import CafecitoCore
import Foundation
import Testing

@Suite("AgentRuns")
struct AgentRunsTests {
    @Test func `no events means no lanes`() {
        #expect(AgentRuns.project([]).lanes.isEmpty)
    }

    @Test func `a foreground call is linked by order and then confirmed by the returned agent id`() throws {
        var runs = AgentRuns()
        runs.apply(call(.toolStarted, "c1", type: "general-purpose"))
        runs.apply(started("s1", type: "general-purpose"))

        let guessed = try #require(runs.lane(agentID: "s1"))
        #expect(guessed.link == .inferred)
        #expect(guessed.delegatingToolUseID == "c1")
        #expect(guessed.parentAgentID == nil)

        runs.apply(event(.toolStarted, tool: "Bash", id: "b1", agent: "s1"))
        runs.apply(stopped("s1", result: "done"))
        runs.apply(call(.toolFinished, "c1", type: "general-purpose", spawned: "s1"))

        let lane = try #require(runs.lane(delegatedBy: "c1"))
        #expect(lane.link == .confirmed)
        #expect(lane.outcome == .finished)
        #expect(lane.toolCallCount == 1)
        #expect(lane.result == "done")
    }

    @Test func `a start after the returned call is confirmed at once`() throws {
        let runs = AgentRuns.project([
            call(.toolStarted, "a"), call(.toolFinished, "a", spawned: "s1"),
            call(.toolStarted, "b"), call(.toolFinished, "b", spawned: "s2"),
            started("s1"), started("s2"),
        ])

        #expect(runs.lane(delegatedBy: "a")?.agentID == "s1")
        #expect(runs.lane(delegatedBy: "b")?.agentID == "s2")
        #expect(runs.lanes.map(\.link) == [.confirmed, .confirmed])
    }

    @Test func `a wrong guess is swapped when the confirmed ids arrive`() throws {
        let runs = AgentRuns.project([
            call(.toolStarted, "a", type: "t"), call(.toolStarted, "b", type: "t"),
            started("s2", type: "t"), started("s1", type: "t"),
            call(.toolFinished, "a", spawned: "s1"), call(.toolFinished, "b", spawned: "s2"),
        ])

        #expect(runs.lane(delegatedBy: "a")?.agentID == "s1")
        #expect(runs.lane(delegatedBy: "b")?.agentID == "s2")
        #expect(runs.lanes.map(\.link) == [.confirmed, .confirmed])
    }

    @Test func `a lane that loses its guess is unlinked`() throws {
        let runs = AgentRuns.project([
            call(.toolStarted, "a"), started("s1"), call(.toolFinished, "a", spawned: "s9"),
        ])

        let lane = try #require(runs.lane(agentID: "s1"))
        #expect(lane.link == .unlinked)
        #expect(lane.delegatingToolUseID == nil)
        #expect(runs.lane(delegatedBy: "a") == nil)
    }

    @Test func `a start with no call is unlinked`() throws {
        let runs = AgentRuns.project([started("s1")])
        #expect(runs.lane(agentID: "s1")?.link == .unlinked)
    }

    @Test func `a different type or session is not guessed`() {
        let runs = AgentRuns.project([
            call(.toolStarted, "a", type: "x"), started("s1", type: "y"),
            call(.toolStarted, "b", type: "y", session: "other"), started("s2", type: "y"),
        ])
        #expect(runs.lanes.map(\.link) == [.unlinked, .unlinked])
    }

    @Test func `a returned call without an id is not guessed`() {
        let runs = AgentRuns.project([call(.toolStarted, "a"), call(.toolFinished, "a"), started("s1")])
        #expect(runs.lane(agentID: "s1")?.link == .unlinked)
    }

    @Test func `the oldest unclaimed call is chosen`() {
        let runs = AgentRuns.project([call(.toolStarted, "a"), call(.toolStarted, "b"), started("s1"), started("s2")])
        #expect(runs.lane(delegatedBy: "a")?.agentID == "s1")
        #expect(runs.lane(delegatedBy: "b")?.agentID == "s2")
    }

    @Test func `a tool event of a subagent makes its lane before the start`() throws {
        let runs = AgentRuns.project([
            call(.toolStarted, "a"), event(.toolStarted, tool: "Bash", id: "b1", agent: "s1"), started("s1"),
        ])
        let lane = try #require(runs.lane(agentID: "s1"))
        #expect(lane.toolUseIDs == ["b1"])
        #expect(lane.link == .inferred)
        #expect(lane.startedAt == date(0))
    }

    @Test func `tool calls count once whatever their events`() throws {
        let runs = AgentRuns.project([
            event(.toolStarted, tool: "Bash", id: "b1", agent: "s1"),
            event(.toolFinished, tool: "Bash", id: "b1", agent: "s1"),
            event(.toolStarted, tool: "Read", id: "b2", agent: "s1"),
            event(.toolStarted, tool: "Read", id: "m1"),
        ])
        #expect(runs.lane(agentID: "s1")?.toolCallCount == 2)
        #expect(runs.lanes.count == 1)
    }

    @Test func `a nested call has the outer subagent as parent`() throws {
        let runs = AgentRuns.project([
            call(.toolStarted, "a"), started("s1"),
            call(.toolStarted, "n", agent: "s1"), started("s2"),
        ])
        #expect(runs.lane(agentID: "s2")?.parentAgentID == "s1")
        #expect(runs.depth(of: "s2") == 2)
        #expect(runs.depth(of: "s1") == 1)
        #expect(runs.depth(of: nil) == 0)
    }

    @Test func `a parent that loops does not hang the depth`() {
        let runs = AgentRuns.project([
            call(.toolStarted, "a", agent: "s2"), started("s1"),
            call(.toolStarted, "b", agent: "s1"), started("s2"),
        ])
        #expect(runs.depth(of: "s1") == 2)
    }

    @Test func `a lane outlives the turn and closes with the session as no result`() throws {
        var runs = AgentRuns.project([call(.toolStarted, "a"), started("s1"), event(.turnFinished)])
        #expect(runs.lane(agentID: "s1")?.outcome == .running)

        runs.apply(event(.sessionEnded))

        #expect(runs.lane(agentID: "s1")?.outcome == .noResult)
    }

    @Test func `a stop records the result and the capture mode`() throws {
        let runs = AgentRuns.project([started("s1"), stopped("s1", result: nil, mode: .metadataOnly)])
        let lane = try #require(runs.lane(agentID: "s1"))
        #expect(lane.result == nil)
        #expect(lane.resultCaptureMode == .metadataOnly)
        #expect(lane.stoppedAt == date(0))
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    private func event(
        _ kind: ActivityEvent.Kind,
        tool: String? = nil,
        id: String? = nil,
        agent: String? = nil,
        session: String? = "s",
    ) -> ActivityEvent {
        ActivityEvent(timestamp: date(0), kind: kind, sessionID: session, toolName: tool, toolUseID: id, agentID: agent)
    }

    private func call(
        _ kind: ActivityEvent.Kind,
        _ id: String,
        type: String? = nil,
        spawned: String? = nil,
        agent: String? = nil,
        session: String? = "s",
    ) -> ActivityEvent {
        ActivityEvent(
            timestamp: date(0),
            kind: kind,
            sessionID: session,
            toolName: ActivityEvent.agentToolName,
            toolUseID: id,
            agentID: agent,
            spawnedAgentID: spawned,
            spawnedAgentType: type,
        )
    }

    private func started(_ agent: String, type: String? = nil) -> ActivityEvent {
        ActivityEvent(timestamp: date(0), kind: .subagentStarted, sessionID: "s", agentID: agent, agentType: type)
    }

    private func stopped(_ agent: String, result: String?, mode: CaptureMode = .full) -> ActivityEvent {
        ActivityEvent(
            timestamp: date(0),
            kind: .subagentStopped,
            sessionID: "s",
            detail: result.map { ActivityEvent.Detail(result: $0) },
            agentID: agent,
            captureMode: mode,
        )
    }
}
