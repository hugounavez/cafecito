import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("Python hook recorder", .serialized)
struct PythonHookRecorderTests {
    private static let kinds = [
        "compaction_started", "notification", "permission_requested", "prompt_submitted",
        "session_ended", "session_started", "subagent_started", "subagent_stopped",
        "tool_failed", "tool_finished", "tool_started", "turn_finished",
    ]

    private static let payload = #"""
    {"session_id":"s1","tool_name":"Bash","tool_use_id":"t1","agent_id":"a1","duration_ms":12,
    "is_interrupt":true,"notification_type":"idle_prompt","agent_type":"explorer",
    "prompt":"secret prompt","error":"Exit code 3\nboom","last_assistant_message":"secret result",
    "tool_input":{"command":"exit 3","file_path":"/a","notebook_path":"/b","path":"/c"}}
    """#

    private static let agentPayload = """
    {"session_id":"s1","tool_name":"Agent","tool_use_id":"t1",
    "tool_response":{"agentId":"a9"},"tool_input":{"subagent_type":"explorer","prompt":"secret instruction"}}
    """

    private func run(
        _ kind: String,
        payload: String = PythonHookRecorderTests.payload,
        eventFile: URL,
        setEventFile: Bool = true,
    ) throws -> PythonRecorder.RecorderRun {
        try PythonRecorder.run(kind, payload: payload, eventFile: eventFile, setEventFile: setEventFile)
    }

    private func lines(in eventFile: URL, count: Int = 1) throws -> [Data] {
        let data = try Data(contentsOf: eventFile)
        #expect(data.last == 0x0A)
        let lines = data.split(separator: 0x0A, omittingEmptySubsequences: false)
        #expect(lines.count == count + 1)
        return lines.dropLast().map { Data($0) }
    }

    private func expectExactLine(
        in eventFile: URL,
        dictionary expected: [String: Any],
        compactJSON: String,
    ) throws {
        let writtenLines = try lines(in: eventFile)
        let line = try #require(writtenLines.first)
        let json = try JSONSerialization.jsonObject(with: line)
        var object = try #require(json as? [String: Any])
        let timestamp = try #require(object.removeValue(forKey: "timestamp") as? Double)
        #expect(abs(timestamp - Date().timeIntervalSince1970) < 30)
        #expect(NSDictionary(dictionary: object).isEqual(to: expected))
        let withoutTimestamp = String(decoding: line, as: UTF8.self).replacingOccurrences(
            of: #",\"timestamp\":-?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?"#,
            with: "",
            options: .regularExpression,
        )
        #expect(withoutTimestamp == compactJSON)
    }

    @Test func `hook commands cover all known event kinds`() throws {
        struct HookConfiguration: Decodable {
            struct Group: Decodable {
                struct Hook: Decodable {
                    let command: String
                }
                let hooks: [Hook]
            }
            let hooks: [String: [Group]]
        }
        let url = try PythonRecorder.script().deletingLastPathComponent().appending(path: "hooks.json")
        let configuration = try JSONDecoder().decode(HookConfiguration.self, from: Data(contentsOf: url))
        let commands = configuration.hooks.values.flatMap { $0 }.flatMap(\.hooks)
        let kinds = try commands.map { hook in
            let word = try #require(hook.command.split(whereSeparator: \.isWhitespace).last)
            return word.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
        #expect(Set(kinds) == Set(Self.kinds))
        for kind in kinds {
            #expect(ActivityEvent.Kind(name: kind) != .unknown(kind))
        }
    }

    @Test(arguments: PythonHookRecorderTests.kinds)
    func `records each hook kind with expected fields`(kind: String) async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data().write(to: eventFile)
            let payload = kind == "tool_finished" ? Self.agentPayload : Self.payload
            let result = try run(kind, payload: payload, eventFile: eventFile)
            result.expectSuccess()
            let writtenLines = try lines(in: eventFile)
            let line = try #require(writtenLines.first)
            #expect(!String(decoding: line, as: UTF8.self).contains(#""error""#))
            let batch = EventCodec.standard.decode(writtenLines)
            #expect(batch.malformedLineCount == 0)
            #expect(batch.events.count == 1)
            let event = try #require(batch.events.first)
            let expected: ActivityEvent
            if kind == "tool_finished" {
                expected = ActivityEvent(
                    timestamp: event.timestamp, kind: .toolFinished, sessionID: "s1",
                    toolName: "Agent", toolUseID: "t1", detail: .init(prompt: "secret instruction"),
                    spawnedAgentID: "a9", spawnedAgentType: "explorer",
                )
            } else {
                expected = ActivityEvent(
                    timestamp: event.timestamp, kind: ActivityEvent.Kind(name: kind), sessionID: "s1",
                    toolName: "Bash", toolUseID: "t1",
                    detail: .init(
                        command: "exit 3",
                        exitStatus: kind == "tool_failed" ? 3 : nil,
                        paths: ["/a", "/b", "/c"],
                        prompt: "secret prompt",
                        result: kind == "subagent_stopped" ? "secret result" : nil,
                    ),
                    agentID: "a1", durationMS: 12, isInterrupt: true,
                    notificationType: "idle_prompt", agentType: "explorer",
                )
            }
            #expect(event == expected)
            #expect(event.detail?.error == nil)
            if kind == "tool_failed" {
                #expect(event.detail?.exitStatus == 3)
            }
        }
    }

    @Test func `failed Bash command has the exact fields`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data().write(to: eventFile)
            let payload = #"{"session_id":"s1","tool_name":"Bash","tool_use_id":"t1","error":"Exit code 3\nboom","tool_input":{"command":"exit 3","file_path":"/a","notebook_path":"/b","path":"/c"}}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "detail": ["command": "exit 3", "exit_status": 3, "paths": ["/a", "/b", "/c"]],
                "kind": "tool_failed", "session_id": "s1", "tool_name": "Bash", "tool_use_id": "t1",
            ], compactJSON: #"{"detail":{"command":"exit 3","exit_status":3,"paths":["/a","/b","/c"]},"kind":"tool_failed","session_id":"s1","tool_name":"Bash","tool_use_id":"t1"}"#)
        }
    }

    @Test(arguments: ["secret error", "Exit code 1"])
    func `failed non-Bash tool records metadata without error text`(error: String) async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let payload = #"{"hook_event_name":"PostToolUseFailure","tool_name":"Read","duration_ms":12,"is_interrupt":true,"error":"\#(error)"}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "duration_ms": 12, "is_interrupt": true,
                "kind": "tool_failed", "tool_name": "Read",
            ], compactJSON: #"{"duration_ms":12,"is_interrupt":true,"kind":"tool_failed","tool_name":"Read"}"#)
            let line = try #require(try lines(in: eventFile).first)
            #expect(!String(decoding: line, as: UTF8.self).contains(error))
        }
    }

    @Test(arguments: ["Command timed out", "Exit code", "Exit code x", "The Exit code 4 was seen"])
    func `failed Bash command without an exit code records no detail`(error: String) async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try run("tool_failed", payload: #"{"tool_name":"Bash","error":"\#(error)"}"#, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "kind": "tool_failed", "tool_name": "Bash",
            ], compactJSON: #"{"kind":"tool_failed","tool_name":"Bash"}"#)
        }
    }

    @Test func `a Bash command that finished has no exit status`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try run("tool_finished", payload: #"{"tool_name":"Bash","error":"Exit code 1"}"#, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "kind": "tool_finished", "tool_name": "Bash",
            ], compactJSON: #"{"kind":"tool_finished","tool_name":"Bash"}"#)
        }
    }

    @Test func `wrong typed fields drop only those fields`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let payload = #"{"session_id":5,"tool_name":"Bash","tool_input":"text","duration_ms":"1"}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "kind": "tool_failed", "tool_name": "Bash",
            ], compactJSON: #"{"kind":"tool_failed","tool_name":"Bash"}"#)
        }
    }

    @Test func `wrong typed tool input fields preserve valid siblings`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let payload = #"{"tool_name":"Bash","duration_ms":12,"is_interrupt":1,"tool_input":{"command":5,"file_path":false,"path":"/a"}}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "detail": ["paths": ["/a"]], "duration_ms": 12,
                "kind": "tool_failed", "tool_name": "Bash",
            ], compactJSON: #"{"detail":{"paths":["/a"]},"duration_ms":12,"kind":"tool_failed","tool_name":"Bash"}"#)
        }
    }

    @Test func `only Agent calls record spawned agent fields and the tool input prompt`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let payload = #"{"tool_name":"Bash","tool_response":{"agentId":"a9"},"tool_input":{"subagent_type":"x","prompt":"p"}}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "kind": "tool_failed", "tool_name": "Bash",
            ], compactJSON: #"{"kind":"tool_failed","tool_name":"Bash"}"#)
        }
    }

    @Test func `a non-object tool response drops only the spawned agent ID`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let payload = #"{"tool_name":"Agent","tool_response":"text","tool_input":{"subagent_type":"x"}}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "kind": "tool_failed", "spawned_agent_type": "x", "tool_name": "Agent",
            ], compactJSON: #"{"kind":"tool_failed","spawned_agent_type":"x","tool_name":"Agent"}"#)
        }
    }

    @Test func `Agent calls record links and instructions without response content`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let payload = #"""
            {"session_id":"s1","tool_name":"Agent","tool_use_id":"t1","agent_type":"general-purpose",
            "last_assistant_message":"secret result",
            "tool_response":{"agentId":"a9","content":"secret content","totalTokens":5},
            "tool_input":{"prompt":"secret instruction","subagent_type":"explorer","description":"secret"}}
            """#
            try run("tool_finished", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "agent_type": "general-purpose", "detail": ["prompt": "secret instruction"],
                "kind": "tool_finished", "session_id": "s1", "spawned_agent_id": "a9",
                "spawned_agent_type": "explorer", "tool_name": "Agent", "tool_use_id": "t1",
            ], compactJSON: #"{"agent_type":"general-purpose","detail":{"prompt":"secret instruction"},"kind":"tool_finished","session_id":"s1","spawned_agent_id":"a9","spawned_agent_type":"explorer","tool_name":"Agent","tool_use_id":"t1"}"#)
        }
    }

    @Test func `long submitted prompt is truncated to 2000 characters`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let cut = String(repeating: "x", count: 2000)
            let long = cut + String(repeating: "y", count: 1000)
            try run("prompt_submitted", payload: #"{"prompt":"\#(long)"}"#, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "detail": ["prompt": cut], "kind": "prompt_submitted",
            ], compactJSON: #"{"detail":{"prompt":"\#(cut)"},"kind":"prompt_submitted"}"#)
        }
    }

    @Test func `long prompt command and paths are truncated to 2000 characters`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let cut = String(repeating: "x", count: 2000)
            let long = cut + String(repeating: "y", count: 1000)
            let payload = #"{"prompt":"\#(long)","error":"\#(long)","tool_input":{"command":"\#(long)","path":"\#(long)"}}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "detail": ["command": cut, "paths": [cut], "prompt": cut], "kind": "tool_failed",
            ], compactJSON: #"{"detail":{"command":"\#(cut)","paths":["\#(cut)"],"prompt":"\#(cut)"},"kind":"tool_failed"}"#)
        }
    }

    @Test func `long subagent result is truncated to 2000 characters`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let cut = String(repeating: "x", count: 2000)
            let long = cut + String(repeating: "y", count: 1000)
            try run("subagent_stopped", payload: #"{"last_assistant_message":"\#(long)"}"#, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "detail": ["result": cut], "kind": "subagent_stopped",
            ], compactJSON: #"{"detail":{"result":"\#(cut)"},"kind":"subagent_stopped"}"#)
        }
    }

    @Test(arguments: ["", "not json", "[1]", #"{"prompt":"#])
    func `unreadable payload still records the hook`(payload: String) async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data().write(to: eventFile)
            let result = try run("session_started", payload: payload, eventFile: eventFile)
            #expect(result.status == 0)
            #expect(result.stderr.contains("payload is not readable"))
            try expectExactLine(in: eventFile, dictionary: [
                "kind": "session_started",
            ], compactJSON: #"{"kind":"session_started"}"#)
        }
    }

    @Test func `two runs append two lines in order`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data().write(to: eventFile)
            try run("session_started", eventFile: eventFile).expectSuccess()
            try run("session_ended", eventFile: eventFile).expectSuccess()
            let batch = EventCodec.standard.decode(try lines(in: eventFile, count: 2))
            #expect(batch.malformedLineCount == 0)
            #expect(batch.events.map(\.kind) == [.sessionStarted, .sessionEnded])
        }
    }

    @Test func `a failed append writes a private failure record and a successful append clears it`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let failure = eventFile.deletingPathExtension().appendingPathExtension("failure")
            try FileManager.default.createDirectory(at: eventFile, withIntermediateDirectories: false)
            let result = try run("session_started", eventFile: eventFile)
            #expect(result.status == 1)
            #expect(result.stderr.contains("cannot write"))
            let detail = try String(contentsOf: failure, encoding: .utf8)
            #expect(detail.split(whereSeparator: \.isNewline).count == 1)
            #expect(detail.contains("Is a directory"))
            let attributes = try FileManager.default.attributesOfItem(atPath: failure.path)
            #expect(attributes[.posixPermissions] as? Int == 0o600)
            try FileManager.default.removeItem(at: eventFile)
            try Data().write(to: eventFile)
            try run("session_started", eventFile: eventFile).expectSuccess()
            #expect(!FileManager.default.fileExists(atPath: failure.path))
        }
    }

    @Test func `a failure record path that is a named pipe does not block the hook`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let failure = eventFile.deletingPathExtension().appendingPathExtension("failure")
            try FileManager.default.createDirectory(at: eventFile, withIntermediateDirectories: false)
            #expect(mkfifo(failure.path, 0o600) == 0)
            let result = try run("session_started", eventFile: eventFile)
            #expect(result.status == 1)
        }
    }

    @Test func `unset event file records nothing`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try run("tool_failed", eventFile: eventFile, setEventFile: false).expectSuccess()
            #expect(!FileManager.default.fileExists(atPath: eventFile.path))
        }
    }

    @Test func `records prompt despite a stale capture file`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data("off".utf8).write(to: directory.appending(path: "events.capture"))
            try run("session_started", eventFile: eventFile).expectSuccess()
            let text = try String(contentsOf: eventFile, encoding: .utf8)
            #expect(text.contains(#""prompt":"secret prompt""#))
        }
    }

    @Test func `event destination in a nonexistent directory fails to write`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let destination = directory.appending(path: "missing/events.jsonl")
            try FileManager.default.createSymbolicLink(at: eventFile, withDestinationURL: destination)
            let result = try run("tool_failed", eventFile: eventFile)
            #expect(result.status == 1)
            #expect(result.stderr.contains("cannot write"))
            #expect(!FileManager.default.fileExists(atPath: destination.path))
        }
    }
}
