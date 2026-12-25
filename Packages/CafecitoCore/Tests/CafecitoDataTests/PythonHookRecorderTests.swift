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

    private struct RecorderError: Error, CustomStringConvertible {
        let description: String
    }

    private struct RecorderRun {
        let status: Int32
        let stderr: String

        func expectSuccess() {
            #expect(status == 0, "Recorder stderr: \(stderr)")
            #expect(stderr.isEmpty)
        }
    }

    private static func script() throws -> URL {
        var directory = URL(filePath: #filePath).deletingLastPathComponent()
        while true {
            let candidate = directory.appending(path: "integrations/claude-code/hooks/record.py")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            let parent = directory.deletingLastPathComponent()
            guard parent.path != directory.path else {
                throw RecorderError(description: "Could not find integrations/claude-code/hooks/record.py above \(#filePath)")
            }
            directory = parent
        }
    }

    private static func python() throws -> URL {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let candidates = ["/usr/bin/python3"] + path.split(separator: ":", omittingEmptySubsequences: false).map {
            URL(filePath: $0.isEmpty ? "." : String($0)).appending(path: "python3").path
        }
        guard let executable = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw RecorderError(description: "python3 is required for recorder tests but was not found at /usr/bin/python3 or on PATH")
        }
        return URL(filePath: executable)
    }

    private func run(
        _ kind: String,
        payload: String = PythonHookRecorderTests.payload,
        eventFile: URL,
        setEventFile: Bool = true,
    ) throws -> RecorderRun {
        let process = Process()
        process.executableURL = try Self.python()
        process.arguments = ["-I", try Self.script().path, kind]
        var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("PYTHON") }
        environment["CAFECITO_EVENT_FILE"] = setEventFile ? eventFile.path : nil
        process.environment = environment
        let input = Pipe()
        let errors = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        let deadline = DispatchTime.now() + 10
        try input.fileHandleForWriting.write(contentsOf: Data(payload.utf8))
        try input.fileHandleForWriting.close()
        guard finished.wait(timeout: deadline) == .success else {
            process.terminate()
            process.waitUntilExit()
            throw RecorderError(description: "Python recorder timed out after 10 seconds for \(kind)")
        }
        let stderr = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return RecorderRun(status: process.terminationStatus, stderr: stderr)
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
        let url = try Self.script().deletingLastPathComponent().appending(path: "hooks.json")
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
    func `records each hook kind in full`(kind: String) async throws {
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
            let expected = try #require(HookRecord.make(
                kind: ActivityEvent.Kind(name: kind),
                payload: Data(payload.utf8),
                captureMode: .full,
                timestamp: event.timestamp,
            ))
            #expect(event == expected.event)
            #expect(event.detail?.error == nil)
            if kind == "tool_failed" {
                #expect(event.detail?.exitStatus == 3)
            }
        }
    }

    @Test func `failed Bash command has the exact full fields`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data().write(to: eventFile)
            let payload = #"{"session_id":"s1","tool_name":"Bash","tool_use_id":"t1","error":"Exit code 3\nboom","tool_input":{"command":"exit 3","file_path":"/a","notebook_path":"/b","path":"/c"}}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "capture_mode": "full",
                "detail": ["command": "exit 3", "exit_status": 3, "paths": ["/a", "/b", "/c"]],
                "kind": "tool_failed", "session_id": "s1", "tool_name": "Bash", "tool_use_id": "t1",
            ], compactJSON: #"{"capture_mode":"full","detail":{"command":"exit 3","exit_status":3,"paths":["/a","/b","/c"]},"kind":"tool_failed","session_id":"s1","tool_name":"Bash","tool_use_id":"t1"}"#)
        }
    }

    @Test func `failed non-Bash tool records metadata without error text`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            let payload = #"{"hook_event_name":"PostToolUseFailure","tool_name":"Read","duration_ms":12,"is_interrupt":true,"error":"secret error"}"#
            try run("tool_failed", payload: payload, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "capture_mode": "full", "duration_ms": 12, "is_interrupt": true,
                "kind": "tool_failed", "tool_name": "Read",
            ], compactJSON: #"{"capture_mode":"full","duration_ms":12,"is_interrupt":true,"kind":"tool_failed","tool_name":"Read"}"#)
            let line = try #require(try lines(in: eventFile).first)
            #expect(!String(decoding: line, as: UTF8.self).contains("secret error"))
        }
    }

    @Test func `failed Bash command without an exit code records no detail`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try run("tool_failed", payload: #"{"tool_name":"Bash","error":"Command timed out"}"#, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "capture_mode": "full", "kind": "tool_failed", "tool_name": "Bash",
            ], compactJSON: #"{"capture_mode":"full","kind":"tool_failed","tool_name":"Bash"}"#)
        }
    }

    @Test func `long text is truncated to 2000 characters`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data().write(to: eventFile)
            let long = String(repeating: "x", count: 3000)
            let cut = String(repeating: "x", count: 2000)
            try run("prompt_submitted", payload: #"{"prompt":"\#(long)"}"#, eventFile: eventFile).expectSuccess()
            try expectExactLine(in: eventFile, dictionary: [
                "capture_mode": "full", "detail": ["prompt": cut], "kind": "prompt_submitted",
            ], compactJSON: #"{"capture_mode":"full","detail":{"prompt":"\#(cut)"},"kind":"prompt_submitted"}"#)
        }
    }

    @Test func `unreadable payload still records the hook`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data().write(to: eventFile)
            let result = try run("session_started", payload: "not json", eventFile: eventFile)
            #expect(result.status == 0)
            #expect(result.stderr.contains("payload is not readable"))
            try expectExactLine(in: eventFile, dictionary: [
                "capture_mode": "full", "kind": "session_started",
            ], compactJSON: #"{"capture_mode":"full","kind":"session_started"}"#)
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

    @Test func `records in full when a stale capture file says off`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "events.jsonl")
            try Data("off".utf8).write(to: directory.appending(path: "events.capture"))
            try run("session_started", eventFile: eventFile).expectSuccess()
            let text = try String(contentsOf: eventFile, encoding: .utf8)
            #expect(text.contains(#""capture_mode":"full""#))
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
