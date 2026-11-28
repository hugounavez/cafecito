@testable import CafecitoCore
import Foundation
import Testing

@Suite("InMemoryEventLog")
struct EventLogTests {
    private func event(_ kind: ActivityEvent.Kind, at seconds: TimeInterval = 0) -> ActivityEvent {
        ActivityEvent(timestamp: Date(timeIntervalSince1970: seconds), kind: kind)
    }

    @Test func startsEmpty() async throws {
        let log = InMemoryEventLog()
        #expect(try await log.events().isEmpty)
    }

    @Test func appendKeepsOrder() async throws {
        let log = InMemoryEventLog()
        try await log.append(event(.sessionStarted, at: 1))
        try await log.append(event(.toolStarted, at: 2))
        let kinds = try await log.events().map(\.kind)
        #expect(kinds == [.sessionStarted, .toolStarted])
    }

    @Test func canStartWithExistingEvents() async throws {
        let log = InMemoryEventLog(events: [event(.sessionStarted)])
        #expect(try await log.events().count == 1)
    }

    @Test func statusCanBeProjectedFromTheLog() async throws {
        let log: EventLog = InMemoryEventLog()
        try await log.append(event(.sessionStarted, at: 1))
        try await log.append(event(.toolFailed, at: 2))
        let status = try AgentStatus.project(await log.events())
        #expect(status == .failed)
    }
}
