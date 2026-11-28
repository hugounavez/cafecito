import Foundation
import Testing
@testable import CafecitoCore

@Suite("AgentStatus")
struct AgentStatusTests {
    private func events(_ kinds: ActivityEvent.Kind...) -> [ActivityEvent] {
        kinds.enumerated().map { index, kind in
            ActivityEvent(timestamp: Date(timeIntervalSince1970: TimeInterval(index)), kind: kind)
        }
    }

    @Test func noEventsMeansNoSession() {
        #expect(AgentStatus.project([]) == .noSession)
    }

    @Test func startedSessionIsIdle() {
        #expect(AgentStatus.project(events(.sessionStarted)) == .idle)
    }

    @Test func toolInProgressMeansRunning() {
        #expect(AgentStatus.project(events(.sessionStarted, .toolStarted)) == .running)
    }

    @Test func failedToolMeansFailed() {
        #expect(AgentStatus.project(events(.sessionStarted, .toolStarted, .toolFailed)) == .failed)
    }

    @Test func nextToolAfterFailureMeansRunningAgain() {
        let log = events(.sessionStarted, .toolFailed, .toolStarted)
        #expect(AgentStatus.project(log) == .running)
    }

    @Test func finishedTurnIsIdle() {
        #expect(AgentStatus.project(events(.sessionStarted, .toolStarted, .turnFinished)) == .idle)
    }

    @Test func endedSessionIsEnded() {
        #expect(AgentStatus.project(events(.sessionStarted, .sessionEnded)) == .ended)
    }

    @Test func unknownEventsAreIgnored() {
        let log = events(.sessionStarted, .toolStarted, .unknown("future"))
        #expect(AgentStatus.project(log) == .running)
    }
}
