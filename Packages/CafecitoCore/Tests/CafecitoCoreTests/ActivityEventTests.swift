import Foundation
import Testing
@testable import CafecitoCore

@Suite("ActivityEvent")
struct ActivityEventTests {
    private func decode(_ json: String) throws -> ActivityEvent {
        try JSONDecoder().decode(ActivityEvent.self, from: Data(json.utf8))
    }

    @Test func decodesKnownKind() throws {
        let event = try decode(#"{"timestamp":0,"kind":"tool_failed"}"#)
        #expect(event.kind == .toolFailed)
    }

    @Test func keepsUnknownKind() throws {
        let event = try decode(#"{"timestamp":0,"kind":"brand_new"}"#)
        #expect(event.kind == .unknown("brand_new"))
    }

    @Test func roundTripKeepsEvent() throws {
        let original = ActivityEvent(timestamp: Date(timeIntervalSince1970: 5), kind: .turnFinished)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ActivityEvent.self, from: data)
        #expect(decoded == original)
    }
}
