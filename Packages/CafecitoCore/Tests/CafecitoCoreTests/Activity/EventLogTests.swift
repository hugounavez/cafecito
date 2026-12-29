@testable import CafecitoCore
import Foundation
import Testing

@Suite("InMemoryEventLog")
struct EventLogTests {
    private func event(_ kind: ActivityEvent.Kind, at seconds: TimeInterval = 0) -> ActivityEvent {
        ActivityEvent(timestamp: Date(timeIntervalSince1970: seconds), kind: kind)
    }

    @Test func `starts empty`() async throws {
        let log = InMemoryEventLog()
        #expect(try await log.events().isEmpty)
    }

    @Test func `append keeps order`() async throws {
        let log = InMemoryEventLog()
        try await log.append(event(.sessionStarted, at: 1))
        try await log.append(event(.toolStarted, at: 2))
        let kinds = try await log.events().map(\.kind)
        #expect(kinds == [.sessionStarted, .toolStarted])
    }

    @Test func `can start with existing events`() async throws {
        let log = InMemoryEventLog(events: [event(.sessionStarted)])
        #expect(try await log.events().count == 1)
    }

    @Test func `status can be projected from the log`() async throws {
        let log: EventLog = InMemoryEventLog()
        try await log.append(event(.sessionStarted, at: 1))
        try await log.append(event(.toolFailed, at: 2))
        let status = try await AgentStatus.project(log.events())
        #expect(status == .failed)
    }
}
