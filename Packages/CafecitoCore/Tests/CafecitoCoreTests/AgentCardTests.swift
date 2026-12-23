@testable import CafecitoCore
import Foundation
import Testing

@Suite("AgentCard")
struct AgentCardTests {
    @Test func `no events is no session`() {
        #expect(AgentCard.project([]) == .empty)
    }

    @Test func `started session is idle`() {
        #expect(AgentCard.project([event(.sessionStarted)]).state == .idle)
    }

    @Test func `running tool shows its command as the latest action`() {
        let card = AgentCard.project([
            event(.sessionStarted),
            event(.toolStarted, tool: "Bash", use: "u1", detail: .init(command: "swift build\nsecond line")),
        ])
        #expect(card.state == .working)
        #expect(card.latestAction == "Bash: swift build")
    }

    @Test func `latest action is the newest tool still running`() {
        let card = AgentCard.project([
            event(.toolStarted, tool: "Bash", use: "u1", detail: .init(command: "ls")),
            event(.toolStarted, tool: "Edit", use: "u2", detail: .init(paths: ["/a/b/Foo.swift"])),
            event(.toolFinished, tool: "Edit", use: "u2"),
        ])
        #expect(card.latestAction == "Bash: ls")
    }

    @Test func `tool without detail shows its name`() {
        let card = AgentCard.project([event(.toolStarted, tool: "Grep", use: "u1")])
        #expect(card.latestAction == "Grep")
    }

    @Test func `finished tool leaves no latest action`() {
        let card = AgentCard.project([
            event(.toolStarted, tool: "Bash", use: "u1"),
            event(.toolFinished, tool: "Bash", use: "u1"),
        ])
        #expect(card.latestAction == nil)
    }

    @Test func `failed tool is failed`() {
        let card = AgentCard.project([event(.toolStarted, use: "u1"), event(.toolFailed, use: "u1")])
        #expect(card.state == .failed)
        #expect(card.latestAction == nil)
    }

    @Test func `permission request is waiting until the next event`() {
        let waiting = AgentCard.project([event(.toolStarted, use: "u1"), event(.permissionRequested)])
        #expect(waiting.state == .waiting)
        #expect(AgentCard.project([event(.permissionRequested), event(.toolStarted, use: "u1")]).state == .working)
    }

    @Test func `waiting notifications wait and others do not`() {
        for type in ["permission_prompt", "idle_prompt", "elicitation_dialog"] {
            #expect(AgentCard.project([event(.notification, notification: type)]).state == .waiting)
        }
        let other = AgentCard.project([event(.sessionStarted), event(.notification, notification: "auth_success")])
        #expect(other.state == .idle)
        #expect(AgentCard.project([event(.notification)]).state == .noSession)
    }

    @Test func `unrelated events keep waiting`() {
        let card = AgentCard.project([event(.permissionRequested), event(.compactionStarted)])
        #expect(card.state == .waiting)
    }

    @Test func `finished turn is done until a new prompt`() {
        #expect(AgentCard.project([event(.toolStarted, use: "u1"), event(.turnFinished)]).state == .done)
        #expect(AgentCard.project([event(.turnFinished), event(.promptSubmitted)]).state == .idle)
    }

    @Test func `ended session is done`() {
        #expect(AgentCard.project([event(.sessionStarted), event(.sessionEnded)]).state == .done)
    }

    @Test func `counts only running subagents`() {
        let card = AgentCard.project([
            event(.toolStarted, tool: "Agent", use: "u1"),
            event(.subagentStarted, agent: "a"),
            event(.subagentStarted, agent: "b"),
            event(.subagentStopped, agent: "a"),
        ])
        #expect(card.subagentCount == 1)
    }

    @Test func `subagent tools do not become the latest action or status`() {
        let card = AgentCard.project([
            event(.sessionStarted),
            event(.toolStarted, tool: "Bash", use: "u1", agent: "a"),
            event(.toolFailed, use: "u1", agent: "a"),
        ])
        #expect(card.state == .idle)
        #expect(card.latestAction == nil)
    }

    @Test func `interrupted tool does not leak into the next turn`() {
        let card = AgentCard.project([
            event(.toolStarted, tool: "Bash", use: "u1"),
            event(.turnFinished),
            event(.promptSubmitted),
            event(.toolStarted, tool: "Edit", use: "u2"),
            event(.toolFinished, tool: "Edit", use: "u2"),
        ])
        #expect(card.latestAction == nil)
    }

    @Test func `subagent permission request makes the tab wait`() {
        let card = AgentCard.project([event(.toolStarted, use: "u1"), event(.permissionRequested, agent: "a")])
        #expect(card.state == .waiting)
    }

    @Test func `subagent activity after its permission request clears waiting`() {
        let card = AgentCard.project([
            event(.toolStarted, tool: "Agent", use: "u1"),
            event(.permissionRequested, agent: "a"),
            event(.toolFinished, use: "u2", agent: "a"),
        ])
        #expect(card.state == .working)
    }

    @Test func `idle prompt after a finished turn waits`() {
        let card = AgentCard.project([event(.turnFinished), event(.notification, notification: "idle_prompt")])
        #expect(card.state == .waiting)
    }

    @Test func `waiting clears when the tool finishes or the session ends`() {
        #expect(AgentCard.project([event(.permissionRequested), event(.toolFinished, use: "u1")]).state != .waiting)
        #expect(AgentCard.project([event(.permissionRequested), event(.sessionEnded)]).state == .done)
    }

    @Test func `new session after a finished turn is idle`() {
        #expect(AgentCard.project([event(.turnFinished), event(.sessionStarted)]).state == .idle)
    }

    @Test func `subagents of a finished turn are not counted`() {
        let card = AgentCard.project([event(.subagentStarted, agent: "a"), event(.turnFinished)])
        #expect(card.subagentCount == 0)
    }

    @Test func `long commands are cut`() {
        let card = AgentCard.project([
            event(.toolStarted, tool: "Bash", use: "u1", detail: .init(command: String(repeating: "x", count: 500))),
        ])
        #expect(card.latestAction?.count == "Bash: ".count + 120)
    }

    @Test func `empty list has an empty order`() {
        #expect([AgentCard]().attentionOrder().isEmpty)
    }

    @Test func `last event time comes from the newest event`() {
        let card = AgentCard.project([event(.sessionStarted, at: 5), event(.turnFinished, at: 9)])
        #expect(card.lastEventAt == Date(timeIntervalSince1970: 9))
    }

    @Test func `attention order puts waiting then failed first and keeps ties stable`() {
        let cards = [
            AgentCard(state: .idle),
            AgentCard(state: .working),
            AgentCard(state: .failed),
            AgentCard(state: .waiting),
            AgentCard(state: .working),
            AgentCard(state: .done),
        ]
        #expect(cards.attentionOrder() == [3, 2, 1, 4, 5, 0])
        #expect(AgentCard.State.allCases.filter(\.needsAttention) == [.waiting, .failed])
    }

    private func event(
        _ kind: ActivityEvent.Kind,
        tool: String? = nil,
        use: String? = nil,
        detail: ActivityEvent.Detail? = nil,
        agent: String? = nil,
        notification: String? = nil,
        at seconds: TimeInterval = 0,
    ) -> ActivityEvent {
        ActivityEvent(
            timestamp: Date(timeIntervalSince1970: seconds),
            kind: kind,
            sessionID: "s",
            toolName: tool,
            toolUseID: use,
            detail: detail,
            agentID: agent,
            notificationType: notification,
        )
    }
}
