import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

private final class DeletingDecoder: JSONDecoder, @unchecked Sendable {
    private let url: URL

    init(url: URL) {
        self.url = url
        super.init()
        dateDecodingStrategy = .secondsSince1970
    }

    override func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try? FileManager.default.removeItem(at: url)
        return try super.decode(type, from: data)
    }
}

@Suite("EventFilePoller.follow", .timeLimit(.minutes(1)))
struct EventFilePollerFollowTests {
    @Test func `streams the malformed line count with the events`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw("garbage\n" + #"{"kind":"session_started","timestamp":1}"# + "\n", to: url)

            var first: EventBatch?
            for try await batch in EventFilePoller(url: url).follow(every: .milliseconds(10)) {
                first = batch
                break
            }
            #expect(first?.malformedLineCount == 1)
            #expect(first?.events == [makeEvent(.sessionStarted, at: 1)])
        }
    }

    @Test func `streams existing and new events in order`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            let log = FileEventLog(url: url)
            try await log.append(makeEvent(.sessionStarted, at: 1))

            let stream = EventFilePoller(url: url).follow(every: .milliseconds(10))
            var received: [ActivityEvent] = []
            for try await batch in stream {
                received += batch.events
                if received.count == 1 {
                    try await log.append(makeEvent(.toolStarted, at: 2))
                }
                if received.count == 2 {
                    break
                }
            }
            #expect(received == [makeEvent(.sessionStarted, at: 1), makeEvent(.toolStarted, at: 2)])
        }
    }
}

@Suite("EventFilePoller")
struct EventFilePollerTests {
    @Test func `a half-written line is delivered once, when complete`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(#"{"kind":"tool_sta"#, to: url)
            var poller = EventFilePoller(url: url)
            let early = try poller.poll()
            #expect(early == .empty)

            try appendRaw(#"rted","timestamp":4}"# + "\n", to: url)
            let batch = try poller.poll()
            #expect(batch.events == [makeEvent(.toolStarted, at: 4)])
            let after = try poller.poll()
            #expect(after == .empty)
        }
    }

    @Test func `deleted and recreated file is read again from the start`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_started", at: 1) + line("tool_started", at: 2), to: url)
            var poller = EventFilePoller(url: url)
            _ = try poller.poll()

            try FileManager.default.removeItem(at: url)
            let whileMissing = try poller.poll()
            #expect(whileMissing == EventBatch(events: [], malformedLineCount: 0, startsOver: true))
            let stillMissing = try poller.poll()
            #expect(stillMissing == .empty)

            try appendRaw(line("turn_finished", at: 9), to: url)
            let batch = try poller.poll()
            #expect(batch.events == [makeEvent(.turnFinished, at: 9)])
            #expect(!batch.startsOver)
        }
    }

    @Test func `file that shrank is read again from the start`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_started", at: 1) + line("tool_started", at: 2), to: url)
            var poller = EventFilePoller(url: url)
            _ = try poller.poll()

            try Data(line("turn_finished", at: 7).utf8).write(to: url)
            let batch = try poller.poll()
            #expect(batch.events == [makeEvent(.turnFinished, at: 7)])
            #expect(batch.startsOver)
        }
    }

    @Test func `first poll returns everything already in the file`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_started", at: 1) + line("tool_started", at: 2), to: url)
            var poller = EventFilePoller(url: url)
            let batch = try poller.poll()
            #expect(batch.events == [makeEvent(.sessionStarted, at: 1), makeEvent(.toolStarted, at: 2)])
            #expect(!batch.startsOver)
        }
    }

    @Test func `keeps events read when the file is deleted during the poll`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_ended", at: 8), to: url)
            let codec = EventCodec(decoder: DeletingDecoder(url: url), encoder: JSONEncoder())
            var poller = EventFilePoller(url: url, codec: codec)

            let batch = try poller.poll()

            #expect(batch.events == [makeEvent(.sessionEnded, at: 8)])
            #expect(!FileManager.default.fileExists(atPath: url.path))
        }
    }

    @Test func `known limit: a rewrite in place past the old size is missed`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_started", at: 1), to: url)
            var poller = EventFilePoller(url: url)
            _ = try poller.poll()

            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: 0)
            try handle.write(contentsOf: Data((10 ..< 40).map { line("tool_started", at: $0) }.joined().utf8))
            try handle.close()

            let batch = try poller.poll()
            #expect(batch.events == (12 ..< 40).map { makeEvent(.toolStarted, at: Double($0)) })
            #expect(batch.malformedLineCount == 1)
        }
    }

    @Test func `later polls return only new events`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_started", at: 1), to: url)
            var poller = EventFilePoller(url: url)
            _ = try poller.poll()
            let unchanged = try poller.poll()
            #expect(unchanged == .empty)

            try appendRaw(line("tool_started", at: 2), to: url)
            let batch = try poller.poll()
            #expect(batch.events == [makeEvent(.toolStarted, at: 2)])
        }
    }

    @Test func `malformed lines are counted and skipped`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_started", at: 1) + "garbage\n" + line("turn_finished", at: 3), to: url)
            var poller = EventFilePoller(url: url)
            let batch = try poller.poll()
            #expect(batch.events.count == 2)
            #expect(batch.malformedLineCount == 1)
        }
    }

    @Test func `missing file gives an empty batch`() async throws {
        try await withTemporaryDirectory { directory in
            var poller = EventFilePoller(url: directory.appendingPathComponent("tab.jsonl"))
            let batch = try poller.poll()
            #expect(batch == .empty)
        }
    }

    @Test func `picks up a file created after the first poll`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            var poller = EventFilePoller(url: url)
            _ = try poller.poll()
            try appendRaw(line("session_started", at: 1), to: url)
            let batch = try poller.poll()
            #expect(batch.events == [makeEvent(.sessionStarted, at: 1)])
        }
    }

    @Test func `polls the file written by FileEventLog`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            let log = FileEventLog(url: url)
            var poller = EventFilePoller(url: url)
            try await log.append(makeEvent(.sessionStarted, at: 1))
            let first = try poller.poll()
            try await log.append(makeEvent(.toolFailed, at: 2))
            let second = try poller.poll()
            #expect(first.events + second.events == [makeEvent(.sessionStarted, at: 1), makeEvent(.toolFailed, at: 2)])
        }
    }

    @Test func `reads a large file in one poll without losing events`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw((0 ..< 6000).map { line("tool_started", at: $0) }.joined(), to: url)
            var poller = EventFilePoller(url: url)

            let first = try poller.poll()
            let second = try poller.poll()

            #expect(first.events.count == 6000)
            #expect(first.events.last == makeEvent(.toolStarted, at: 5999))
            #expect(first.malformedLineCount == 0)
            #expect(second == .empty)
        }
    }

    @Test func `replaced file is detected even when it is bigger than the old one`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(line("session_started", at: 1), to: url)
            var poller = EventFilePoller(url: url)
            _ = try poller.poll()

            let replacement = directory.appendingPathComponent("new.jsonl")
            try appendRaw((10 ..< 30).map { line("tool_started", at: $0) }.joined(), to: replacement)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: replacement)

            let batch = try poller.poll()
            #expect(batch.events.count == 20)
            #expect(batch.events.first == makeEvent(.toolStarted, at: 10))
            #expect(batch.startsOver)
        }
    }

    @Test func `uses the codec it is given`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appendingPathComponent("tab.jsonl")
            try appendRaw(#"{"kind":"turn_finished","timestamp":"1970-01-01T00:00:05Z"}"# + "\n", to: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var poller = EventFilePoller(url: url, codec: EventCodec(decoder: decoder, encoder: JSONEncoder()))
            let batch = try poller.poll()
            #expect(batch.events == [makeEvent(.turnFinished, at: 5)])
        }
    }

    private func line(_ kind: String, at seconds: Int) -> String {
        #"{"kind":"\#(kind)","timestamp":\#(seconds)}"# + "\n"
    }
}
