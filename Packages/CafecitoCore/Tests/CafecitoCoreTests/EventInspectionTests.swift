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
        isInterrupt: Bool? = nil,
    ) -> ActivityEvent {
        ActivityEvent(
            timestamp: Date(timeIntervalSince1970: 1),
            kind: kind,
            toolName: tool,
            toolUseID: "a",
            detail: detail,
            isInterrupt: isInterrupt,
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

    @Test func `an event without fields omits them`() throws {
        #expect(try values(event(.sessionStarted)) == Array(repeating: .notPartOfEvent, count: 6))
    }

    @Test func `a missing prompt is omitted`() throws {
        #expect(try values(event(.promptSubmitted))[4] == .notPartOfEvent)
    }

    @Test func `a prompt is shown as written`() throws {
        let prompt = "**bold** [link](https://example.com)\n\tnext"
        let values = try values(event(.promptSubmitted, detail: .init(prompt: prompt)))

        #expect(values[4] == recorded(prompt))
    }

    @Test func `a shell call without details reports only the missing exit status`() throws {
        let values = try values(
            event(.toolStarted, tool: "Bash"),
            event(.toolFinished, tool: "Bash"),
        )

        #expect(values == [.notPartOfEvent, .notPartOfEvent, .notReported, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent])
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

    @Test func `a failed call without error text omits the error`() throws {
        let values = try values(
            event(.toolStarted, tool: "Bash", detail: .init(command: "ls")),
            event(.toolFailed, tool: "Bash"),
        )

        #expect(values[0] == recorded("ls"))
        #expect(values[3] == .notPartOfEvent)
    }

    @Test func `a call without input details omits them`() throws {
        let values = try values(
            event(.toolStarted, tool: "mcp__x"),
            event(.toolFinished, tool: "mcp__x"),
        )

        #expect(values[0] == .notPartOfEvent)
        #expect(values[1] == .notPartOfEvent)
    }

    @Test func `a command without paths omits the paths`() throws {
        let values = try values(
            event(.toolStarted, tool: "mcp__x", detail: .init(command: "ls")),
        )

        #expect(values[1] == .notPartOfEvent)
    }

    @Test func `a permission request shows the requested command`() throws {
        let values = try values(event(.permissionRequested, tool: "Bash", detail: .init(command: "rm x")))

        #expect(values == [recorded("rm x"), .notPartOfEvent, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent])
    }

    @Test func `an exit status without a command is shown`() throws {
        let values = try values(
            event(.toolStarted, tool: "Bash"),
            event(.toolFailed, tool: "Bash", detail: .init(exitStatus: 3)),
        )

        #expect(values[0] == .notPartOfEvent)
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
    private func delegation(hasText: Bool, stopped: Bool = true) throws -> EventInspection {
        var feed = ActivityFeed()
        feed.apply(ActivityEvent(
            timestamp: Date(timeIntervalSince1970: 1), kind: .toolStarted, sessionID: "s", toolName: "Agent", toolUseID: "c",
            detail: hasText ? ActivityEvent.Detail(prompt: "look around") : nil,
        ))
        feed.apply(ActivityEvent(timestamp: Date(timeIntervalSince1970: 2), kind: .subagentStarted, sessionID: "s", agentID: "a"))
        if stopped {
            feed.apply(ActivityEvent(
                timestamp: Date(timeIntervalSince1970: 3), kind: .subagentStopped, sessionID: "s",
                detail: hasText ? ActivityEvent.Detail(result: "found it") : nil, agentID: "a",
            ))
        }
        let row = try #require(feed.rows.first)
        return try #require(EventInspection(row.content))
    }

    @Test func `a delegation shows the instruction and the result`() throws {
        let inspection = try delegation(hasText: true)

        #expect(inspection.fields.map(\.value) == [
            .notPartOfEvent, .notPartOfEvent, .notPartOfEvent, .notPartOfEvent,
            .recorded("look around", mayBeCut: false), .recorded("found it", mayBeCut: false),
        ])
        #expect(inspection.title == "Subagent")
    }

    @Test func `a delegation without text omits its fields`() throws {
        let values = try delegation(hasText: false).fields.map(\.value)
        #expect(values[4] == .notPartOfEvent)
        #expect(values[5] == .notPartOfEvent)
    }

    @Test func `a running delegation has no result yet`() throws {
        #expect(try delegation(hasText: true, stopped: false).fields.last?.value == .notPartOfEvent)
    }
}
