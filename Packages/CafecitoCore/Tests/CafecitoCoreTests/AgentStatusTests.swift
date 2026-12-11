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

    private func events(_ kinds: ActivityEvent.Kind...) -> [ActivityEvent] {
        kinds.enumerated().map { index, kind in
            ActivityEvent(timestamp: Date(timeIntervalSince1970: TimeInterval(index)), kind: kind)
        }
    }
}
