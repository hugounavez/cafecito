@testable import CafecitoCore
import Foundation
import Testing

@Suite("TimelineFollow")
struct TimelineFollowTests {
    @Test func `initially follows the current time`() {
        let follow = makeFollow()
        #expect(follow.mode == .following)
        #expect(follow.isFollowing)
        #expect(follow.newEventCount == 0)
        #expect(follow.canScrollEarlier)
        #expect(!follow.canScrollLater)
        #expect(follow.windowEnd(at: date(1100)) == date(1100))
    }

    @Test func `only events received while browsing count as new`() {
        var follow = makeFollow()
        follow.eventsChanged(count: 12, earliest: date(0))
        follow.scroll(to: date(800))
        #expect(follow.newEventCount == 0)
        follow.eventsChanged(count: 14, earliest: date(0))
        follow.eventsChanged(count: 15, earliest: date(0))
        #expect(follow.newEventCount == 3)
        #expect(follow.mode == .browsing(windowEnd: date(800)))
        #expect(follow.canScrollLater)
    }

    @Test(arguments: [999.0, 1000, 1100])
    func `scrolling to the live edge or beyond resumes following`(end: TimeInterval) {
        var follow = makeFollow()
        follow.scrollEarlier()
        follow.eventsChanged(count: 12, earliest: date(0))
        follow.scroll(to: date(end))
        #expect(follow.isFollowing)
        #expect(follow.windowEnd(at: date(1000)) == date(1000))
        #expect(follow.newEventCount == 0)
    }

    @Test func `scrolling too far back clamps to include the earliest event with a margin`() {
        var follow = makeFollow()
        follow.scroll(to: date(-100))
        #expect(follow.windowEnd(at: date(1000)) == date(90))
        #expect(!follow.canScrollEarlier)
    }

    @Test func `no events or no timestamp prevents browsing`() {
        for earliest: Date? in [nil, date(0)] {
            var follow = TimelineFollow(now: date(1000), span: 100, eventCount: 0, earliest: earliest)
            follow.scrollEarlier()
            #expect(follow.isFollowing)
            #expect(!follow.canScrollEarlier)
        }
        var follow = TimelineFollow(now: date(1000), span: 100, eventCount: 10, earliest: nil)
        follow.scrollEarlier()
        #expect(follow.isFollowing)
    }

    @Test func `history shrink resets new count and reclamps the window`() {
        var follow = makeFollow()
        follow.scroll(to: date(200))
        follow.eventsChanged(count: 12, earliest: date(0))
        follow.eventsChanged(count: 8, earliest: date(300))
        #expect(follow.newEventCount == 0)
        #expect(follow.windowEnd(at: date(1000)) == date(390))
        follow.eventsChanged(count: 9, earliest: date(300))
        #expect(follow.newEventCount == 1)
    }

    @Test func `clearing events resumes following`() {
        var follow = makeFollow()
        follow.scrollEarlier()
        follow.eventsChanged(count: 12, earliest: date(0))
        follow.eventsChanged(count: 0, earliest: nil)
        #expect(follow.isFollowing)
        #expect(follow.newEventCount == 0)
        #expect(!follow.canScrollEarlier)
    }

    @Test func `backwards clock resumes following when the window reaches now`() {
        var follow = makeFollow()
        follow.scroll(to: date(800))
        follow.tick(now: date(900))
        #expect(follow.mode == .browsing(windowEnd: date(800)))
        follow.eventsChanged(count: 12, earliest: date(0))
        follow.tick(now: date(700))
        #expect(follow.isFollowing)
        #expect(follow.newEventCount == 0)
        #expect(follow.windowEnd(at: date(700)) == date(700))
    }

    @Test func `forward clock keeps a browsing window fixed`() {
        var follow = makeFollow()
        follow.scrollEarlier()
        follow.tick(now: date(1200))
        #expect(follow.windowEnd(at: date(1200)) == date(950))
        #expect(!follow.isFollowing)
    }

    @Test func `jump resumes following and clears new events`() {
        var follow = makeFollow()
        follow.scrollEarlier()
        follow.eventsChanged(count: 12, earliest: date(0))
        follow.jump()
        #expect(follow.isFollowing)
        #expect(follow.newEventCount == 0)
    }

    @Test func `span changes preserve following and reclamp browsing`() {
        var follow = makeFollow()
        follow.spanChanged(200)
        #expect(follow.isFollowing)
        follow.scroll(to: date(10))
        #expect(follow.mode == .browsing(windowEnd: date(180)))
        follow.spanChanged(300)
        #expect(follow.mode == .browsing(windowEnd: date(270)))
        follow.spanChanged(2000)
        #expect(follow.isFollowing)
    }

    @Test func `invalid scroll clock and span inputs are ignored`() {
        var follow = makeFollow()
        follow.scrollEarlier()
        let previous = follow
        for value: TimeInterval in [.nan, .infinity, -.infinity] {
            follow.scroll(to: date(value))
            follow.tick(now: date(value))
            follow.spanChanged(value)
            #expect(follow == previous)
        }
        follow.spanChanged(0)
        follow.spanChanged(-1)
        #expect(follow == previous)
    }

    @Test func `earlier and later step by half a span`() {
        var follow = makeFollow()
        follow.scrollEarlier()
        #expect(follow.mode == .browsing(windowEnd: date(950)))
        follow.scrollEarlier()
        #expect(follow.mode == .browsing(windowEnd: date(900)))
        follow.scrollLater()
        #expect(follow.mode == .browsing(windowEnd: date(950)))
        follow.scrollLater()
        #expect(follow.isFollowing)
    }

    @Test func `custom tolerance defines the live edge`() {
        var follow = TimelineFollow(now: date(1000), span: 100, eventCount: 10, earliest: date(0), tolerance: 5)
        follow.scroll(to: date(994))
        #expect(!follow.isFollowing)
        follow.scroll(to: date(995))
        #expect(follow.isFollowing)
    }

    @Test func `status and jump labels describe browsing and new events`() {
        var follow = makeFollow()
        #expect(follow.statusLabel(timeText: "12:00:00") == "Following live")
        #expect(follow.jumpTitle == "Jump to latest")
        follow.scrollEarlier()
        #expect(follow.statusLabel(timeText: "12:00:00") == "Paused at 12:00:00")
        #expect(follow.jumpTitle == "Jump to latest")
        follow.eventsChanged(count: 13, earliest: date(0))
        #expect(follow.jumpTitle == "Jump to latest (3 new)")
    }

    @Test(arguments: [(0, "Jump to latest"), (1, "Jump to latest (1 new)"), (120, "Jump to latest (120 new)")])
    func `jump title shows the new event count`(newCount: Int, expected: String) {
        var follow = makeFollow()
        follow.eventsChanged(count: 12, earliest: date(0))
        follow.scroll(to: date(800))
        follow.eventsChanged(count: 12 + newCount, earliest: date(0))
        #expect(follow.jumpTitle == expected)
    }

    @Test func `a later earliest event means history was replaced and resets the count`() {
        var follow = makeFollow()
        follow.scroll(to: date(800))
        follow.eventsChanged(count: 15, earliest: date(0))
        #expect(follow.newEventCount == 5)
        follow.eventsChanged(count: 20, earliest: date(500))
        #expect(follow.newEventCount == 0)
    }

    @Test func `ticking while following adds no new events`() {
        var follow = makeFollow()
        follow.tick(now: date(1200))
        #expect(follow.isFollowing)
        #expect(follow.newEventCount == 0)
    }

    @Test func `a future earliest event leaves nothing to browse`() {
        var follow = TimelineFollow(now: date(1000), span: 100, eventCount: 3, earliest: date(5000))
        follow.scroll(to: date(500))
        #expect(follow.isFollowing)
        #expect(!follow.canScrollEarlier)
    }

    @Test func `history counts every event across tabs and finds the earliest finite timestamp`() {
        let tabs = [
            TimelineTab(id: UUID(), title: "First", events: [
                ActivityEvent(timestamp: date(100), kind: .toolStarted),
                ActivityEvent(timestamp: date(.nan), kind: .toolStarted),
            ]),
            TimelineTab(id: UUID(), title: "Second", events: [
                ActivityEvent(timestamp: date(50), kind: .toolStarted),
            ]),
            TimelineTab(id: UUID(), title: "Empty", events: []),
        ]
        let history = TimelineTab.history(in: tabs)
        #expect(history.count == 3)
        #expect(history.earliest == date(50))
        #expect(TimelineTab.history(in: []).count == 0)
        #expect(TimelineTab.history(in: []).earliest == nil)
    }

    private func makeFollow() -> TimelineFollow {
        TimelineFollow(now: date(1000), span: 100, eventCount: 10, earliest: date(0))
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }
}

@Suite("TimelineTick relative labels")
struct TimelineTickRelativeTests {
    @Test func `ticks of a paused window are labelled against the real now`() {
        let end = Date(timeIntervalSinceReferenceDate: 1000)
        let ticks = TimelineScale(span: 60).ticks(endingAt: end)
        let now = end.addingTimeInterval(300)
        #expect(ticks.last?.relative(to: now).label == "-5m")
        #expect(ticks.last?.relative(to: end).label == "now")
        #expect(ticks.last?.relative(to: now).position == ticks.last?.position)
    }
}
