@testable import CafecitoCore
import Foundation
import Testing

@Suite("ActivityEvent")
struct ActivityEventTests {
    private func decode(_ json: String) throws -> ActivityEvent {
        try JSONDecoder().decode(ActivityEvent.self, from: Data(json.utf8))
    }

    @Test func `decodes known kind`() throws {
        let event = try decode(#"{"timestamp":0,"kind":"tool_failed"}"#)
        #expect(event.kind == .toolFailed)
    }

    @Test func `keeps unknown kind`() throws {
        let event = try decode(#"{"timestamp":0,"kind":"brand_new"}"#)
        #expect(event.kind == .unknown("brand_new"))
    }

    @Test func `round trip keeps event`() throws {
        let original = ActivityEvent(timestamp: Date(timeIntervalSince1970: 5), kind: .turnFinished)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ActivityEvent.self, from: data)
        #expect(decoded == original)
    }
}

@Suite("ActivityEvent schema")
struct ActivityEventSchemaTests {
    private func decode(_ json: String) throws -> ActivityEvent {
        try JSONDecoder().decode(ActivityEvent.self, from: Data(json.utf8))
    }

    private func encoded(_ event: ActivityEvent) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .secondsSince1970
        return try String(decoding: encoder.encode(event), as: UTF8.self)
    }

    @Test func `old line decodes with every new field empty`() throws {
        let event = try decode(#"{"timestamp":0,"kind":"tool_started"}"#)
        #expect(event.sessionID == nil)
        #expect(event.toolName == nil)
        #expect(event.toolUseID == nil)
        #expect(event.detail == nil)
        #expect(event.agentID == nil)
        #expect(event.durationMS == nil)
        #expect(event.isInterrupt == nil)
        #expect(event.notificationType == nil)
    }

    @Test func `full line decodes every field`() throws {
        let event = try decode(
            #"{"timestamp":1,"kind":"tool_failed","session_id":"s1","tool_name":"Bash","tool_use_id":"toolu_1","#
                + #""detail":{"command":"ls","paths":["a","b"],"exit_status":2,"prompt":"hi","error":"no"},"#
                + #""agent_id":"a1","duration_ms":12,"is_interrupt":false,"notification_type":"idle_prompt"}"#,
        )
        #expect(event.sessionID == "s1")
        #expect(event.toolName == "Bash")
        #expect(event.toolUseID == "toolu_1")
        #expect(event.detail == .init(command: "ls", error: "no", exitStatus: 2, paths: ["a", "b"], prompt: "hi"))
        #expect(event.agentID == "a1")
        #expect(event.durationMS == 12)
        #expect(event.isInterrupt == false)
        #expect(event.notificationType == "idle_prompt")
    }

    @Test func `old event line still decodes error text`() throws {
        let event = try decode(#"{"timestamp":1,"kind":"tool_failed","detail":{"error":"boom"}}"#)
        #expect(event.detail?.error == "boom")
    }

    @Test func `partial detail keeps the other fields empty`() throws {
        let event = try decode(#"{"timestamp":1,"kind":"tool_started","detail":{"command":"ls"}}"#)
        #expect(event.detail == .init(command: "ls"))
    }

    @Test func `unknown keys are ignored`() throws {
        let event = try decode(#"{"timestamp":1,"kind":"tool_started","later":1,"detail":{"later":true}}"#)
        #expect(event.kind == .toolStarted)
        #expect(event.detail == .init())
    }

    @Test func `empty fields are not written`() throws {
        let json = try encoded(ActivityEvent(timestamp: Date(timeIntervalSince1970: 1), kind: .turnFinished))
        #expect(json == #"{"kind":"turn_finished","timestamp":1}"#)
    }

    @Test func `full event round trips`() throws {
        let original = ActivityEvent(
            timestamp: Date(timeIntervalSince1970: 9),
            kind: .toolFailed,
            sessionID: "s1",
            toolName: "Bash",
            toolUseID: "toolu_1",
            detail: .init(command: "ls", error: "e", exitStatus: 1, paths: ["a"], prompt: "p"),
            agentID: "a1",
            durationMS: 12,
            isInterrupt: true,
            notificationType: "idle_prompt",
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = try decoder.decode(ActivityEvent.self, from: Data(encoded(original).utf8))
        #expect(decoded == original)
    }

    @Test func `wrong field type fails to decode`() {
        #expect(throws: DecodingError.self) {
            try decode(#"{"timestamp":1,"kind":"tool_started","session_id":5}"#)
        }
    }
}

@Suite("ActivityEvent.Kind names")
struct ActivityEventKindTests {
    private static let known: [(name: String, kind: ActivityEvent.Kind)] = [
        ("compaction_started", .compactionStarted),
        ("notification", .notification),
        ("permission_requested", .permissionRequested),
        ("prompt_submitted", .promptSubmitted),
        ("session_ended", .sessionEnded),
        ("session_started", .sessionStarted),
        ("tool_failed", .toolFailed),
        ("tool_finished", .toolFinished),
        ("tool_started", .toolStarted),
        ("turn_finished", .turnFinished),
    ]

    @Test(arguments: known) func `known name decodes to its kind`(entry: (name: String, kind: ActivityEvent.Kind)) throws {
        let data = Data(#"{"timestamp":0,"kind":"\#(entry.name)"}"#.utf8)
        #expect(try JSONDecoder().decode(ActivityEvent.self, from: data).kind == entry.kind)
    }

    @Test(arguments: known) func `known kind encodes to its name`(entry: (name: String, kind: ActivityEvent.Kind)) throws {
        let data = try JSONEncoder().encode(ActivityEvent(timestamp: Date(timeIntervalSince1970: 0), kind: entry.kind))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["kind"] as? String == entry.name)
    }

    @Test func `unknown name survives a round trip`() throws {
        let original = ActivityEvent(timestamp: Date(timeIntervalSince1970: 0), kind: .unknown("later_kind"))
        let decoded = try JSONDecoder().decode(ActivityEvent.self, from: JSONEncoder().encode(original))
        #expect(decoded == original)
    }
}
