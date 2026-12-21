import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("HookRecord")
struct HookRecordTests {
    private static let payload = """
    {"session_id":"s1","tool_name":"Bash","tool_use_id":"t1","agent_id":"a1","duration_ms":12,
    "is_interrupt":true,"notification_type":"idle_prompt","prompt":"secret prompt","error":"secret error",
    "message":"secret message","cwd":"/secret","tool_response":"secret response",
    "tool_input":{"command":"secret command","file_path":"/secret/a","notebook_path":"/secret/b","path":"/secret/c"}}
    """

    private func record(_ payload: String, mode: CaptureMode) throws -> HookRecord {
        try #require(make(payload, mode: mode))
    }

    private func make(_ payload: String, mode: CaptureMode) -> HookRecord? {
        HookRecord.make(
            kind: .toolFailed,
            payload: Data(payload.utf8),
            captureMode: mode,
            timestamp: Date(timeIntervalSince1970: 1),
        )
    }

    @Test func `metadata mode keeps ids and drops every text`() throws {
        let event = try record(Self.payload, mode: .metadataOnly).event

        #expect(event.sessionID == "s1")
        #expect(event.toolName == "Bash")
        #expect(event.toolUseID == "t1")
        #expect(event.agentID == "a1")
        #expect(event.durationMS == 12)
        #expect(event.isInterrupt == true)
        #expect(event.notificationType == "idle_prompt")
        #expect(event.detail == nil)
        let line = try EventCodec.standard.line(for: event)
        #expect(!String(decoding: line, as: UTF8.self).contains("secret"))
    }

    @Test func `full mode keeps the text`() throws {
        #expect(try record(Self.payload, mode: .full).event.detail == .init(
            command: "secret command",
            error: "secret error",
            paths: ["/secret/a", "/secret/b", "/secret/c"],
            prompt: "secret prompt",
        ))
    }

    @Test(arguments: [CaptureMode.full, .metadataOnly])
    func `the line says which capture mode wrote it`(mode: CaptureMode) throws {
        let line = try EventCodec.standard.line(for: record(Self.payload, mode: mode).event)

        #expect(String(decoding: line, as: UTF8.self).contains(#""capture_mode":"\#(mode.rawValue)""#))
    }

    @Test func `long text is cut`() throws {
        let long = String(repeating: "x", count: 3000)
        let payload = #"{"prompt":"\#(long)","error":"\#(long)","tool_input":{"command":"\#(long)","path":"\#(long)"}}"#

        let detail = try record(payload, mode: .full).event.detail

        #expect(detail?.prompt?.count == 2000)
        #expect(detail?.error?.count == 2000)
        #expect(detail?.command?.count == 2000)
        #expect(detail?.paths?.first?.count == 2000)
    }

    @Test func `a field of an unexpected type drops only that field`() throws {
        let result = try record(#"{"session_id":5,"tool_name":"Bash","tool_input":"text","duration_ms":"1"}"#, mode: .full)

        #expect(result.isPayloadReadable)
        #expect(result.event.toolName == "Bash")
        #expect(result.event.sessionID == nil)
        #expect(result.event.durationMS == nil)
        #expect(result.event.detail == nil)
    }

    @Test(arguments: ["", "not json", "[1]", #"{"prompt":"#])
    func `unreadable payload still records that the hook ran`(payload: String) throws {
        let result = try record(payload, mode: .full)

        #expect(!result.isPayloadReadable)
        #expect(result.event == ActivityEvent(timestamp: Date(timeIntervalSince1970: 1), kind: .toolFailed, captureMode: .full))
    }

    @Test func `off records nothing`() {
        #expect(make(Self.payload, mode: .off) == nil)
    }
}
