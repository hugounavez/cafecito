@testable import CafecitoCore
import Foundation
import Testing

@Suite("AgentStatus")
struct AgentStatusTests {
    @Test func `applying events one at a time moves through each status`() {
        let log = events(.sessionStarted, .toolStarted, .toolFailed, .unknown("future"), .turnFinished)
        var seen: [AgentStatus] = []
        var status = AgentStatus.noSession
        for event in log {
            status = status.applying(event)
            seen.append(status)
        }
        #expect(seen == [.idle, .running, .failed, .failed, .idle])
    }

    @Test func `ended session is ended`() {
        #expect(AgentStatus.project(events(.sessionStarted, .sessionEnded)) == .ended)
    }

    @Test func `failed tool means failed`() {
        #expect(AgentStatus.project(events(.sessionStarted, .toolStarted, .toolFailed)) == .failed)
    }

    @Test func `finished turn is idle`() {
        #expect(AgentStatus.project(events(.sessionStarted, .toolStarted, .turnFinished)) == .idle)
    }

    @Test func `next tool after failure means running again`() {
        let log = events(.sessionStarted, .toolFailed, .toolStarted)
        #expect(AgentStatus.project(log) == .running)
    }

    @Test func `no events means no session`() {
        #expect(AgentStatus.project([]) == .noSession)
    }

    @Test func `started session is idle`() {
        #expect(AgentStatus.project(events(.sessionStarted)) == .idle)
    }

    @Test func `tool in progress means running`() {
        #expect(AgentStatus.project(events(.sessionStarted, .toolStarted)) == .running)
    }

    @Test func `unknown events are ignored`() {
        let log = events(.sessionStarted, .toolStarted, .unknown("future"))
        #expect(AgentStatus.project(log) == .running)
    }

    @Test(arguments: [
        ActivityEvent.Kind.compactionStarted, .notification, .permissionRequested, .promptSubmitted, .toolFinished,
    ], [
        AgentStatus.noSession, .idle, .running, .failed, .ended,
    ])
    func `hook events that carry no status leave it unchanged`(kind: ActivityEvent.Kind, status: AgentStatus) {
        let event = ActivityEvent(timestamp: Date(timeIntervalSince1970: 0), kind: kind)
        #expect(status.applying(event) == status)
    }

    @Test func `events of a subagent never change the status of the tab`() {
        let kinds: [ActivityEvent.Kind] = [.toolStarted, .toolFailed, .toolFinished, .turnFinished, .subagentStarted, .subagentStopped]
        for kind in kinds {
            let event = ActivityEvent(timestamp: Date(timeIntervalSince1970: 0), kind: kind, agentID: "s1")
            #expect(AgentStatus.idle.applying(event) == .idle)
            #expect(AgentStatus.running.applying(event) == .running)
        }
    }

    @Test func `subagent events carry no status of their own`() {
        for kind in [ActivityEvent.Kind.subagentStarted, .subagentStopped] {
            let event = ActivityEvent(timestamp: Date(timeIntervalSince1970: 0), kind: kind)
            #expect(AgentStatus.running.applying(event) == .running)
        }
    }

    private func events(_ kinds: ActivityEvent.Kind...) -> [ActivityEvent] {
        kinds.enumerated().map { index, kind in
            ActivityEvent(timestamp: Date(timeIntervalSince1970: TimeInterval(index)), kind: kind)
        }
    }
}
