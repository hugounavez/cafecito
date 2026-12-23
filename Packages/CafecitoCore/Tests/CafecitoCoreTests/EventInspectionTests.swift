@testable import CafecitoCore
import Foundation
import Testing

@Suite("EventInspection")
struct EventInspectionTests {
    private typealias Value = EventInspection.Field.Value

    private func event(
        _ kind: ActivityEvent.Kind,
        tool: String? = nil,
        detail: ActivityEvent.Detail? = nil,
        mode: CaptureMode? = .full,
        isInterrupt: Bool? = nil,
    ) -> ActivityEvent {
        ActivityEvent(
            timestamp: Date(timeIntervalSince1970: 1),
            kind: kind,
            toolName: tool,
            toolUseID: "a",
            detail: detail,
            isInterrupt: isInterrupt,
            captureMode: mode,
        )
    }

    private func values(_ events: ActivityEvent...) throws -> [Value] {
        var feed = ActivityFeed()
        feed.apply(contentsOf: events)
        let row = try #require(feed.rows.last)
        return try #require(EventInspection(row.content)).fields.map(\.value)
    }

    private func recorded(_ text: String) -> Value {
        .recorded(text, mayBeCut: false)
    }

    @Test func `fields keep a fixed order`() throws {
        let inspection = try #require(EventInspection(.event(event(.sessionStarted))))

        #expect(inspection.fields.map(\.name) == [.command, .paths, .exitStatus, .error, .prompt, .result])
        #expect(inspection.title == "Session started")
        #expect(inspection.date == Date(timeIntervalSince1970: 1))
    }

    @Test func `quiet rows have nothing to inspect`() {
        #expect(EventInspection(.quiet(600)) == nil)
    }

    @Test(arguments: [CaptureMode.full, .metadataOnly])
    func `an event without fields says so in every mode`(mode: CaptureMode) throws {
        #expect(try values(event(.sessionStarted, mode: mode)) == Array(repeating: .notPartOfEvent, count: 6))
    }

    @Test(arguments: [
        (CaptureMode?.some(.full), EventInspection.Field.Value.noneRecorded),
        (.metadataOnly, .notCaptured),
        (nil, .unknownCapture),
    ])
    func `a missing prompt is explained by the capture mode`(mode: CaptureMode?, expected: EventInspection.Field.Value) throws {
        #expect(try values(event(.promptSubmitted, mode: mode))[4] == expected)
    }

    @Test func `an unknown capture mode reads as unknown`() throws {
        let line = Data(#"{"kind":"prompt_submitted","timestamp":1,"capture_mode":"later"}"#.utf8)
        let decoded = try JSONDecoder().decode(ActivityEvent.self, from: line)

        #expect(try values(decoded)[4] == .unknownCapture)
    }

    @Test func `a prompt is shown as written`() throws {
        let prompt = "**bold** [link](https://example.com)\n\tnext"
        let values = try values(event(.promptSubmitted, detail: .init(prompt: prompt)))

        #expect(values[4] == recorded(prompt))
    }

    @Test func `a shell call in metadata mode captures no command and reports no exit status without one`() throws {
        let values = try values(
            event(.toolStarted, tool: "Bash", mode: .metadataOnly),
            event(.toolFinished, tool: "Bash", mode: .metadataOnly),
        )

        #expect(values == [.notCaptured, .notPartOfEvent, .notReported, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent])
    }

    @Test func `a file call has paths and no command or exit status`() throws {
        let values = try values(event(.toolStarted, tool: "Read", detail: .init(paths: ["/a", "/b"])))

        #expect(values == [.notPartOfEvent, recorded("/a\n/b"), .notPartOfEvent, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent])
    }

    @Test(arguments: [nil, true])
    func `a failed or interrupted call shows its error`(isInterrupt: Bool?) throws {
        let values = try values(
            event(.toolStarted, tool: "Bash", detail: .init(command: "false")),
            event(.toolFailed, tool: "Bash", detail: .init(error: "boom"), isInterrupt: isInterrupt),
        )

        #expect(values == [recorded("false"), .notPartOfEvent, .notReported, recorded("boom"), .notPartOfEvent, .notPartOfEvent])
    }

    @Test func `an error dropped by metadata mode after a full start is not captured`() throws {
        let values = try values(
            event(.toolStarted, tool: "Bash", detail: .init(command: "ls")),
            event(.toolFailed, tool: "Bash", mode: .metadataOnly),
        )

        #expect(values[0] == recorded("ls"))
        #expect(values[3] == .notCaptured)
    }

    @Test func `a full result answers for an input dropped at the start`() throws {
        let values = try values(
            event(.toolStarted, tool: "mcp__x", mode: .metadataOnly),
            event(.toolFinished, tool: "mcp__x"),
        )

        #expect(values[0] == .noneRecorded)
        #expect(values[1] == .noneRecorded)
    }

    @Test func `text recorded before the capture mode was stored counts as full`() throws {
        let values = try values(
            event(.toolStarted, tool: "mcp__x", detail: .init(command: "ls"), mode: nil),
        )

        #expect(values[1] == .noneRecorded)
    }

    @Test func `a permission request shows the requested command`() throws {
        let values = try values(event(.permissionRequested, tool: "Bash", detail: .init(command: "rm x")))

        #expect(values == [recorded("rm x"), .notPartOfEvent, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent])
    }

    @Test func `an exit status recorded in metadata mode is shown`() throws {
        let values = try values(
            event(.toolStarted, tool: "Bash", mode: .metadataOnly),
            event(.toolFailed, tool: "Bash", detail: .init(exitStatus: 3), mode: .metadataOnly),
        )

        #expect(values[0] == .notCaptured)
        #expect(values[2] == recorded("3"))
    }

    @Test func `a recorded exit status is shown`() throws {
        let values = try values(event(.toolFinished, tool: "Bash", detail: .init(exitStatus: 2)))

        #expect(values[2] == recorded("2"))
    }

    @Test func `text at the recording limit is marked as possibly cut`() throws {
        let prompt = String(repeating: "x", count: ActivityEvent.Detail.textLimit)
        let values = try values(event(.promptSubmitted, detail: .init(prompt: prompt)))

        #expect(values[4] == .recorded(prompt, mayBeCut: true))
    }

    @Test func `invisible control characters are made visible`() throws {
        let values = try values(event(.promptSubmitted, detail: .init(prompt: "a\u{1B}[2Jb\u{202E}c\rd\r\ne")))

        #expect(values[4] == recorded("a\\u{1B}[2Jb\\u{202E}c\\u{D}d\ne"))
    }
}

@Suite("EventInspection of subagents")
struct SubagentInspectionTests {
    private func delegation(mode: CaptureMode, stopped: Bool = true) throws -> EventInspection {
        var feed = ActivityFeed()
        feed.apply(ActivityEvent(
            timestamp: Date(timeIntervalSince1970: 1), kind: .toolStarted, sessionID: "s", toolName: "Agent", toolUseID: "c",
            detail: mode == .full ? ActivityEvent.Detail(prompt: "look around") : nil, captureMode: mode,
        ))
        feed.apply(ActivityEvent(timestamp: Date(timeIntervalSince1970: 2), kind: .subagentStarted, sessionID: "s", agentID: "a"))
        if stopped {
            feed.apply(ActivityEvent(
                timestamp: Date(timeIntervalSince1970: 3), kind: .subagentStopped, sessionID: "s",
                detail: mode == .full ? ActivityEvent.Detail(result: "found it") : nil, agentID: "a", captureMode: mode,
            ))
        }
        let row = try #require(feed.rows.first)
        return try #require(EventInspection(row.content))
    }

    @Test func `a delegation shows the instruction and the result in full mode`() throws {
        let inspection = try delegation(mode: .full)

        #expect(inspection.fields.map(\.value) == [
            .notPartOfEvent, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent,
            .recorded("look around", mayBeCut: false), .recorded("found it", mayBeCut: false),
        ])
        #expect(inspection.title == "Subagent")
    }

    @Test func `a delegation in metadata mode says the text was not captured`() throws {
        let values = try delegation(mode: .metadataOnly).fields.map(\.value)
        #expect(values[4] == .notCaptured)
        #expect(values[5] == .notCaptured)
    }

    @Test func `a running delegation has no result yet`() throws {
        #expect(try delegation(mode: .full, stopped: false).fields.last?.value == .notPartOfEvent)
    }
}
