@testable import CafecitoCore
import Foundation
import Testing

@Suite("Delegation rows")
struct DelegationTests {
    @Test func `an agent call is one delegation row that stays running until the subagent stops`() throws {
        var feed = ActivityFeed()
        feed.apply(contentsOf: [
            call(.toolStarted, 1, type: "general-purpose"),
            start(2, type: "general-purpose"),
            call(.toolFinished, 3, spawned: "s1"),
        ])

        #expect(feed.rows.count == 1)
        let before = try delegation(feed.rows[0])
        #expect(before.status == .running)
        #expect(before.link == .confirmed)

        feed.apply(event(.toolStarted, 4, tool: "Bash", id: "b1", agent: "s1"))
        feed.apply(stop(5, result: "all good"))

        let after = try delegation(feed.rows[0])
        #expect(feed.rows.count == 2)
        #expect(after.status == .finished)
        #expect(after.result == "all good")
        #expect(after.toolCallCount == 1)
        #expect(after.seconds == 3)
        #expect(after.agentType == "general-purpose")
    }

    @Test func `child tool rows carry the lane depth and label`() throws {
        let feed = makeFeed([
            call(.toolStarted, 1, type: "t"), start(2, type: "t"),
            event(.toolStarted, 3, tool: "Bash", id: "b1", agent: "s1", agentType: "t"),
            event(.toolStarted, 4, tool: "Read", id: "m1"),
        ])

        #expect(feed.rows.map(\.laneDepth) == [0, 1, 0])
        #expect(feed.rows.map(\.laneLabel) == [nil, "t", nil])
    }

    @Test func `a subagent event with a call gets no row of its own`() {
        let feed = makeFeed([call(.toolStarted, 1), start(2), stop(3, result: nil)])
        #expect(feed.rows.count == 1)
    }

    @Test func `a subagent event with no call gets its own row`() {
        let feed = makeFeed([start(1), stop(2, result: nil)])
        #expect(feed.rows.map(\.content) == [.event(start(1)), .event(stop(2, result: nil))])
    }

    @Test func `a failed agent call is a failed delegation`() throws {
        let feed = makeFeed([call(.toolStarted, 1), call(.toolFailed, 2)])
        let row = try #require(feed.rows.first)
        #expect(try delegation(row).status == .failed)
        #expect(row.content.isFailedToolCall)
    }

    @Test func `a returned call without a known subagent is finished`() throws {
        let feed = makeFeed([call(.toolStarted, 1), call(.toolFinished, 2)])
        #expect(try delegation(feed.rows[0]).status == .finished)
    }

    @Test func `a returned call with an id and no stop yet is still running`() throws {
        let feed = makeFeed([call(.toolStarted, 1), call(.toolFinished, 2, spawned: "s1")])
        #expect(try delegation(feed.rows[0]).status == .running)
    }

    @Test func `the session end leaves an open subagent with no result`() throws {
        let feed = makeFeed([call(.toolStarted, 1), start(2), event(.sessionEnded, 3)])
        #expect(try delegation(feed.rows[0]).status == .noResult)
    }

    private func delegation(_ row: ActivityFeed.Row) throws -> Delegation {
        guard case let .delegation(delegation) = row.content else {
            throw DelegationTestError.notDelegation
        }
        return delegation
    }

    private func makeFeed(_ events: [ActivityEvent]) -> ActivityFeed {
        var feed = ActivityFeed()
        feed.apply(contentsOf: events)
        return feed
    }

    private func event(
        _ kind: ActivityEvent.Kind,
        _ seconds: TimeInterval,
        tool: String? = nil,
        id: String? = nil,
        agent: String? = nil,
        agentType: String? = nil,
    ) -> ActivityEvent {
        ActivityEvent(
            timestamp: Date(timeIntervalSince1970: seconds),
            kind: kind,
            sessionID: "s",
            toolName: tool,
            toolUseID: id,
            agentID: agent,
            agentType: agentType,
        )
    }

    private func call(_ kind: ActivityEvent.Kind, _ seconds: TimeInterval, type: String? = nil, spawned: String? = nil) -> ActivityEvent {
        ActivityEvent(
            timestamp: Date(timeIntervalSince1970: seconds),
            kind: kind,
            sessionID: "s",
            toolName: ActivityEvent.agentToolName,
            toolUseID: "c1",
            spawnedAgentID: spawned,
            spawnedAgentType: type,
        )
    }

    private func start(_ seconds: TimeInterval, type: String? = nil) -> ActivityEvent {
        ActivityEvent(
            timestamp: Date(timeIntervalSince1970: seconds), kind: .subagentStarted, sessionID: "s", agentID: "s1", agentType: type,
        )
    }

    private func stop(_ seconds: TimeInterval, result: String?) -> ActivityEvent {
        ActivityEvent(
            timestamp: Date(timeIntervalSince1970: seconds),
            kind: .subagentStopped,
            sessionID: "s",
            detail: result.map { ActivityEvent.Detail(result: $0) },
            agentID: "s1",
            captureMode: .full,
        )
    }
}

private enum DelegationTestError: Error {
    case notDelegation
}
