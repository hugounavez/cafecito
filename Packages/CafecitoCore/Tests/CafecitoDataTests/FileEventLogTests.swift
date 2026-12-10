import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("FileEventLog")
struct FileEventLogTests {
    @Test func `append after a torn line keeps the new event`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(#"{"kind":"tool_sta"#, to: url)
            let callLog = CallLog()
            let log = FileEventLog(url: url, onMalformedLines: { callLog.record("\($0)") })

            try await log.append(makeEvent(.turnFinished, at: 5))

            let events = try await log.events()
            #expect(events == [makeEvent(.turnFinished, at: 5)])
            #expect(callLog.calls == ["1"])
        }
    }

    @Test func `appended events come back in order`() async throws {
        try await withTemporaryDirectory { directory in
            let log = FileEventLog(url: directory.appendingPathComponent("tab.jsonl"))
            try await log.append(makeEvent(.sessionStarted, at: 1))
            try await log.append(makeEvent(.toolStarted, at: 2))
            let events = try await log.events()
            #expect(events == [
                makeEvent(.sessionStarted, at: 1),
                makeEvent(.toolStarted, at: 2),
            ])
        }
    }

    @Test func `concurrent appends through one log are all kept`() async throws {
        try await withTemporaryDirectory { directory in
            let callLog = CallLog()
            let log = FileEventLog(
                url: directory.appendingPathComponent("tab.jsonl"),
                onMalformedLines: { callLog.record("\($0)") },
            )
            await withTaskGroup(of: Void.self) { group in
                for writer in 0 ..< 8 {
                    group.addTask {
                        for index in 0 ..< 50 {
                            try? await log.append(makeEvent(.toolStarted, at: Double(writer * 100 + index)))
                        }
                    }
                }
            }
            let events = try await log.events()
            #expect(events.count == 400)
            #expect(callLog.calls.isEmpty)
        }
    }

    @Test func `counts malformed lines and keeps the rest`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(
                #"{"kind":"session_started","timestamp":1}"# + "\n"
                    + "not json\n"
                    + #"{"timestamp":2}"# + "\n"
                    + #"{"kind":"turn_finished","timestamp":3}"# + "\n",
                to: url,
            )
            let callLog = CallLog()
            let events = try await FileEventLog(url: url, onMalformedLines: { callLog.record("\($0)") }).events()
            #expect(events == [makeEvent(.sessionStarted, at: 1), makeEvent(.turnFinished, at: 3)])
            #expect(callLog.calls == ["2"])
        }
    }

    @Test func `creates missing parent directories`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("a/b/tab.jsonl")
            try await FileEventLog(url: url).append(makeEvent(.sessionStarted))
            #expect(FileManager.default.fileExists(atPath: url.path))
        }
    }

    @Test func `file is private to the user`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try await FileEventLog(url: url).append(makeEvent(.sessionStarted))
            let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
            #expect(permissions == 0o600)
        }
    }

    @Test func `ignores a torn last line`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(#"{"kind":"session_started","timestamp":1}"# + "\n" + #"{"kind":"tool_sta"#, to: url)
            let callLog = CallLog()
            let events = try await FileEventLog(url: url, onMalformedLines: { callLog.record("\($0)") }).events()
            #expect(events == [makeEvent(.sessionStarted, at: 1)])
            #expect(callLog.calls.isEmpty)
        }
    }

    @Test func `keeps unknown kinds`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(#"{"kind":"brand_new","timestamp":1}"# + "\n", to: url)
            let events = try await FileEventLog(url: url).events()
            #expect(events == [makeEvent(.unknown("brand_new"), at: 1)])
        }
    }

    @Test func `missing file means no events`() async throws {
        try await withTemporaryDirectory { directory in
            let log = FileEventLog(url: directory.appendingPathComponent("tab.jsonl"))
            let events = try await log.events()
            #expect(events.isEmpty)
        }
    }

    @Test func `survives a new instance on the same file`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try await FileEventLog(url: url).append(makeEvent(.turnFinished, at: 3))
            let events = try await FileEventLog(url: url).events()
            #expect(events == [makeEvent(.turnFinished, at: 3)])
        }
    }

    @Test func `uses the codec it is given`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = .sortedKeys
            let log = FileEventLog(url: url, codec: EventCodec(decoder: decoder, encoder: encoder))

            try await log.append(makeEvent(.turnFinished, at: 5))

            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(text == #"{"kind":"turn_finished","timestamp":"1970-01-01T00:00:05Z"}"# + "\n")
            let events = try await log.events()
            #expect(events == [makeEvent(.turnFinished, at: 5)])
        }
    }

    @Test func `uses the file manager it is given`() async throws {
        try await withTemporaryDirectory { directory in
            let callLog = CallLog()
            let log = FileEventLog(
                url: directory.appendingPathComponent("tab.jsonl"),
                fileManager: RecordingFileManager(callLog: callLog),
            )

            try await log.append(makeEvent(.sessionStarted, at: 1))

            #expect(callLog.calls.contains("createDirectory"))
            let events = try await log.events()
            #expect(events == [makeEvent(.sessionStarted, at: 1)])
        }
    }

    @Test func `works through the event log protocol`() async throws {
        try await withTemporaryDirectory { directory in
            let log: EventLog = FileEventLog(url: directory.appendingPathComponent("tab.jsonl"))
            try await log.append(makeEvent(.sessionStarted, at: 1))
            try await log.append(makeEvent(.toolFailed, at: 2))
            let status = try await AgentStatus.project(log.events())
            #expect(status == .failed)
        }
    }

    @Test func `writes one JSON object per line with epoch seconds`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try await FileEventLog(url: url).append(makeEvent(.toolFailed, at: 1_700_000_000))
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(text == #"{"kind":"tool_failed","timestamp":1700000000}"# + "\n")
        }
    }
}
