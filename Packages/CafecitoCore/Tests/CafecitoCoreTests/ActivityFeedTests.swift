@testable import CafecitoCore
import Foundation
import Testing

@Suite("ActivityFeed")
struct ActivityFeedTests {
    @Test func `no events means no rows and no quiet time`() {
        let feed = ActivityFeed()
        #expect(feed.rows.isEmpty)
        #expect(feed.ongoingQuiet(at: FixedTimeSource(seconds: 10000).now()) == nil)
    }

    @Test(arguments: [
        ActivityEvent.Kind.compactionStarted, .notification, .permissionRequested, .promptSubmitted,
        .sessionEnded, .sessionStarted, .turnFinished, .unknown("later"),
    ])
    func `an event that is not a tool step has its own row`(kind: ActivityEvent.Kind) {
        #expect(contents([event(kind, at: 1)]) == [.event(event(kind, at: 1))])
    }

    @Test func `a tool call is one row that stays where it started`() {
        let started = [
            event(.toolStarted, at: 1, id: "a"),
            event(.notification, at: 2),
        ]
        var feed = makeFeed(started)
        let before = Array(feed.rows)

        feed.apply(event(.toolFinished, at: 3, id: "a"))

        #expect(feed.rows.map(\.id) == before.map(\.id))
        #expect(toolOutcomes(before) == [.running])
        #expect(toolOutcomes(Array(feed.rows)) == [.succeeded])
        #expect(feed.rows.last?.content == .event(event(.notification, at: 2)))
    }

    @Test func `a row is found by its id until the feed starts over`() throws {
        var feed = makeFeed([event(.sessionStarted)])
        let id = try #require(feed.rows.first?.id)
        #expect(feed.row(id: id) == feed.rows.first)

        feed.reset()
        feed.apply(event(.sessionStarted))

        #expect(feed.row(id: id) == nil)
    }

    @Test func `a result without a start still gets a row`() {
        let feed = makeFeed([event(.toolFailed, id: "a")])
        #expect(toolOutcomes(Array(feed.rows)) == [.failed])
    }

    @Test func `only a failed tool call is marked as failed`() {
        let rows = contents([
            event(.toolStarted, id: "running"),
            event(.toolFinished, id: "succeeded"),
            event(.toolFailed, id: "failed"),
            event(.toolFailed, id: "interrupted", isInterrupt: true),
            event(.toolStarted, id: "abandoned", session: "s"),
            event(.sessionEnded, session: "s"),
            event(.notification),
        ])
        #expect(rows.map(\.isFailedToolCall) == [false, false, true, false, false, false, false])
    }

    @Test func `a start without a tool use id gets no row`() {
        #expect(makeFeed([event(.toolStarted)]).rows.isEmpty)
    }

    @Test func `the end of a turn updates the rows of calls left open`() {
        let feed = makeFeed([
            event(.toolStarted, at: 1, id: "a"),
            event(.turnFinished, at: 2),
        ])
        #expect(toolOutcomes(Array(feed.rows)) == [.noResult])
    }

    @Test(arguments: [(179, 0), (180, 1), (600, 1)])
    func `a gap of at least three minutes gets a quiet row`(seconds: Int, quietRows: Int) {
        let rows = contents([event(.sessionStarted, at: 0), event(.promptSubmitted, at: TimeInterval(seconds))])
        #expect(rows.count == 2 + quietRows)
        if quietRows == 1 {
            #expect(rows[1] == .quiet(TimeInterval(seconds)))
        }
    }

    @Test func `a long tool call is quiet until its result`() {
        let rows = contents([
            event(.toolStarted, at: 0, id: "a"),
            event(.toolFinished, at: 300, id: "a"),
        ])
        #expect(rows.count == 2)
        #expect(rows.last == .quiet(300))
    }

    @Test func `quiet time is measured from the last event even without a row`() {
        let rows = contents([
            event(.toolStarted, at: 0, id: "a"),
            event(.toolFinished, at: 100, id: "a"),
            event(.turnFinished, at: 200),
        ])
        #expect(rows.count == 2)
    }

    @Test func `events out of order make no quiet row`() {
        let rows = contents([event(.notification, at: 1000), event(.notification, at: 0)])
        #expect(rows.count == 2)
    }

    @Test func `the threshold can be changed`() {
        let feed = makeFeed(
            [event(.sessionStarted, at: 0), event(.turnFinished, at: 10)],
            quietThreshold: 10,
        )
        #expect(feed.rows.count == 3)
    }

    @Test(arguments: [(179.0, TimeInterval?.none), (180, 180), (900, 900), (-500, nil)])
    func `quiet time since the last event grows with the clock`(seconds: TimeInterval, expected: TimeInterval?) {
        let feed = makeFeed([event(.turnFinished, at: 0)])
        #expect(feed.ongoingQuiet(at: FixedTimeSource(seconds: seconds).now()) == expected)
    }

    @Test func `an ended session is not reported as quiet`() {
        let feed = makeFeed([event(.sessionEnded, at: 0, session: "s")])
        #expect(feed.ongoingQuiet(at: date(900)) == nil)
    }

    @Test func `a nested session ending does not hide quiet time of a running call`() {
        let feed = makeFeed([
            event(.toolStarted, at: 0, id: "a", session: "outer"),
            event(.sessionEnded, at: 1, session: "inner"),
        ])
        #expect(feed.ongoingQuiet(at: date(901)) == 900)
    }

    @Test func `reset empties the feed and never reuses a row id`() {
        var feed = makeFeed([event(.sessionStarted, at: 0)], quietThreshold: 10)
        let old = feed.rows.map(\.id)

        feed.reset()

        #expect(feed.rows.isEmpty)
        #expect(feed.ongoingQuiet(at: date(900)) == nil)
        feed.apply(contentsOf: [event(.sessionStarted, at: 100), event(.turnFinished, at: 110)])
        #expect(feed.rows.count == 3)
        #expect(Set(feed.rows.map(\.id)).isDisjoint(with: old))
    }

    @Test func `reset forgets earlier tool calls`() {
        var feed = makeFeed([event(.toolStarted, id: "a")])
        feed.reset()
        feed.apply(event(.toolFinished, id: "a"))
        #expect(toolOutcomes(Array(feed.rows)) == [.succeeded])
    }

    @Test(.timeLimit(.minutes(1)))
    func `holds ten thousand rows built one event at a time`() {
        var feed = ActivityFeed()
        for number in 0 ..< 5000 {
            let time = TimeInterval(number)
            feed.apply(event(.toolStarted, at: time, id: "\(number)"))
            feed.apply(event(.notification, at: time))
            feed.apply(event(.toolFinished, at: time, id: "\(number)"))
        }

        #expect(feed.rows.count == 10000)
        #expect(Set(feed.rows.map(\.id)).count == 10000)
        #expect(toolOutcomes(Array(feed.rows)) == Array(repeating: .succeeded, count: 5000))
    }

    private func makeFeed(
        _ events: [ActivityEvent],
        quietThreshold: TimeInterval = ActivityFeed.defaultQuietThreshold,
    ) -> ActivityFeed {
        var feed = ActivityFeed(quietThreshold: quietThreshold)
        feed.apply(contentsOf: events)
        return feed
    }

    private func contents(_ events: [ActivityEvent]) -> [ActivityFeed.Row.Content] {
        makeFeed(events).rows.map(\.content)
    }

    private func toolOutcomes(_ rows: [ActivityFeed.Row]) -> [ToolCall.Outcome] {
        rows.compactMap { row in
            guard case let .toolCall(call) = row.content else { return nil }
            return call.outcome
        }
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    private func event(
        _ kind: ActivityEvent.Kind,
        at seconds: TimeInterval = 0,
        id: String? = nil,
        session: String? = nil,
        isInterrupt: Bool? = nil,
    ) -> ActivityEvent {
        ActivityEvent(timestamp: date(seconds), kind: kind, sessionID: session, toolUseID: id, isInterrupt: isInterrupt)
    }
}

private struct FixedTimeSource: TimeSource {
    let seconds: TimeInterval

    func now() -> Date {
        Date(timeIntervalSince1970: seconds)
    }
}
