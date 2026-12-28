import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("EventCodec")
struct EventCodecTests {
    @Test func `old shaped line still decodes`() {
        let line = Data(#"{"kind":"session_started","timestamp":3}"#.utf8)
        let batch = EventCodec.standard.decode([line])
        #expect(batch.events == [makeEvent(.sessionStarted, at: 3)])
        #expect(batch.malformedLineCount == 0)
    }

    @Test func `event with new fields survives a line`() throws {
        let event = ActivityEvent(
            timestamp: Date(timeIntervalSince1970: 4),
            kind: .toolStarted,
            sessionID: "s1",
            toolName: "Bash",
            toolUseID: "toolu_1",
            detail: .init(command: "ls", exitStatus: 0, result: "done"),
            agentType: "general-purpose",
            spawnedAgentID: "a1",
            spawnedAgentType: "general-purpose",
        )
        let line = try EventCodec.standard.line(for: event)
        let batch = EventCodec.standard.decode([line])
        #expect(batch.events == [event])
    }

    @Test func `a legacy capture mode keeps the line`() {
        let line = Data(#"{"kind":"session_started","timestamp":3,"capture_mode":"metadata"}"#.utf8)
        let batch = EventCodec.standard.decode([line])
        #expect(batch.events == [ActivityEvent(timestamp: Date(timeIntervalSince1970: 3), kind: .sessionStarted)])
        #expect(batch.malformedLineCount == 0)
    }

    @Test func `line with a wrong field type counts as malformed`() {
        let line = Data(#"{"kind":"tool_started","timestamp":3,"session_id":5}"#.utf8)
        let batch = EventCodec.standard.decode([line])
        #expect(batch.events.isEmpty)
        #expect(batch.malformedLineCount == 1)
    }
}
