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
        #expect(detail?.error == nil)
        #expect(detail?.command?.count == 2000)
        #expect(detail?.paths?.first?.count == 2000)
    }

    private func failure(_ error: String, tool: String = "Bash", kind: ActivityEvent.Kind = .toolFailed, mode: CaptureMode) throws -> ActivityEvent {
        let payload = Data(#"{"tool_name":"\#(tool)","error":"\#(error)"}"#.utf8)
        return try #require(HookRecord.make(kind: kind, payload: payload, captureMode: mode, timestamp: Date(timeIntervalSince1970: 1))).event
    }

    @Test func `a failed command keeps its exit code in full mode and drops the error text`() throws {
        let event = try failure(#"Exit code 3\nsecret"#, mode: .full)

        #expect(event.detail == .init(exitStatus: 3))
        let line = String(decoding: try EventCodec.standard.line(for: event), as: UTF8.self)
        #expect(line.contains(#""exit_status":3"#))
        #expect(!line.contains(#""error""#))
        #expect(!line.contains("secret"))
    }

    @Test func `a failed command keeps only its exit code in metadata mode`() throws {
        let event = try failure(#"Exit code 127\nsecret"#, mode: .metadataOnly)

        #expect(event.detail == .init(exitStatus: 127))
        let line = String(decoding: try EventCodec.standard.line(for: event), as: UTF8.self)
        #expect(line.contains(#""exit_status":127"#))
        #expect(!line.contains("secret"))
    }

    @Test(arguments: [CaptureMode.full, .metadataOnly])
    func `a failure without an exit code records none`(mode: CaptureMode) throws {
        #expect(try failure("Command timed out", mode: mode).detail?.exitStatus == nil)
        #expect(try failure("Exit code", mode: mode).detail?.exitStatus == nil)
        #expect(try failure("Exit code x", mode: mode).detail?.exitStatus == nil)
        #expect(try failure("The Exit code 4 was seen", mode: mode).detail?.exitStatus == nil)
    }

    @Test func `only a failed shell command has an exit code`() throws {
        #expect(try failure("Exit code 1", tool: "Read", mode: .metadataOnly).detail == nil)
        #expect(try failure("Exit code 1", kind: .toolFinished, mode: .metadataOnly).detail == nil)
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

    private static let agentPayload = """
    {"session_id":"s1","tool_name":"Agent","tool_use_id":"t1","agent_type":"general-purpose",
    "last_assistant_message":"secret result",
    "tool_response":{"agentId":"a9","content":"secret content","totalTokens":5},
    "tool_input":{"prompt":"secret instruction","subagent_type":"explorer","description":"secret"}}
    """

    @Test func `an agent call keeps the link fields in every mode and the instruction in full mode`() throws {
        let metadata = try record(Self.agentPayload, mode: .metadataOnly).event
        #expect(metadata.spawnedAgentID == "a9")
        #expect(metadata.spawnedAgentType == "explorer")
        #expect(metadata.agentType == "general-purpose")
        #expect(metadata.detail == nil)
        let line = String(decoding: try EventCodec.standard.line(for: metadata), as: UTF8.self)
        #expect(!line.contains("secret"))

        let full = try record(Self.agentPayload, mode: .full).event
        #expect(full.detail == .init(prompt: "secret instruction"))
        #expect(!String(decoding: try EventCodec.standard.line(for: full), as: UTF8.self).contains("secret content"))
    }

    @Test func `only an agent call fills the spawned fields`() throws {
        let payload = #"{"tool_name":"Bash","tool_response":{"agentId":"a9"},"tool_input":{"subagent_type":"x","prompt":"p"}}"#
        let event = try record(payload, mode: .full).event

        #expect(event.spawnedAgentID == nil)
        #expect(event.spawnedAgentType == nil)
        #expect(event.detail == nil)
    }

    @Test func `a tool response that is not an object drops only the link`() throws {
        let event = try record(#"{"tool_name":"Agent","tool_response":"text","tool_input":{"subagent_type":"x"}}"#, mode: .full).event

        #expect(event.spawnedAgentID == nil)
        #expect(event.spawnedAgentType == "x")
    }

    @Test func `the result of a subagent is kept only for its stop, in full mode`() throws {
        let payload = Data(Self.agentPayload.utf8)
        let make = { (kind: ActivityEvent.Kind, mode: CaptureMode) in
            HookRecord.make(kind: kind, payload: payload, captureMode: mode, timestamp: Date(timeIntervalSince1970: 1))?.event
        }

        #expect(make(.subagentStopped, .full)?.detail?.result == "secret result")
        #expect(make(.subagentStopped, .metadataOnly)?.detail == nil)
        #expect(make(.turnFinished, .full)?.detail?.result == nil)
    }

    @Test func `the result is cut like other text`() throws {
        let long = String(repeating: "x", count: 3000)
        let payload = Data(#"{"last_assistant_message":"\#(long)"}"#.utf8)
        let record = HookRecord.make(kind: .subagentStopped, payload: payload, captureMode: .full, timestamp: Date(timeIntervalSince1970: 1))
        #expect(record?.event.detail?.result?.count == 2000)
    }

    @Test func `off records nothing`() {
        #expect(make(Self.payload, mode: .off) == nil)
    }
}
