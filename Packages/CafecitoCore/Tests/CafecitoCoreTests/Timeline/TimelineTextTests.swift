import CafecitoCore
import Foundation
import Testing

@Suite("Timeline display")
struct TimelineTextTests {
    private let now = Date(timeIntervalSince1970: 1300)

    @Test func `every timeline kind has distinct display values`() {
        let kinds = TimelineKind.allCases
        #expect(Set(kinds.map(\.label)).count == kinds.count)
        #expect(Set(kinds.map(\.symbolName)).count == kinds.count)
        #expect(Set(kinds.map(\.colorToken)).count == kinds.count)
    }

    @Test func `picker spans and labels match the timeline choices`() {
        #expect(TimelineScale.pickerSpans.map(\.span) == [60, 300, 900, 3600])
        #expect(TimelineScale.pickerSpans.map(\.pickerLabel) == ["1m", "5m", "15m", "1h"])
        #expect(TimelineScale.defaultWindow.span == 900)
    }

    @Test func `refresh interval follows the seconds per pixel and never drops below one`() {
        #expect(TimelineScale(span: 60).refreshInterval(trackWidth: 600) == 1)
        #expect(TimelineScale(span: 3600).refreshInterval(trackWidth: 600) == 6)
        #expect(TimelineScale(span: 3600).refreshInterval(trackWidth: 0) == 1)
        #expect(TimelineScale(span: 3600).refreshInterval(trackWidth: .nan) == 1)
    }

    @Test(arguments: [
        (Double.nan, "just now"),
        (-1.0, "just now"),
        (0.0, "just now"),
        (0.9, "just now"),
        (1.0, "1 second ago"),
        (12.0, "12 seconds ago"),
        (59.0, "59 seconds ago"),
        (60.0, "1 minute ago"),
        (119.0, "1 minute ago"),
        (3599.0, "59 minutes ago"),
        (86399.0, "23 hours ago"),
        (120.0, "2 minutes ago"),
        (3600.0, "1 hour ago"),
        (7200.0, "2 hours ago"),
        (86400.0, "1 day ago"),
        (259_200.0, "3 days ago"),
    ])
    func `age uses elapsed whole units`(_ sample: (Double, String)) {
        #expect(TimelineText.age(of: now.addingTimeInterval(-sample.0), now: now) == sample.1)
    }

    @Test func `counts and empty lanes`() {
        let empty = lane([])
        #expect(TimelineText.eventCount(1) == "1 event")
        #expect(TimelineText.eventCount(12) == "12 events")
        #expect(TimelineText.laneSummary(empty, now: now) == "Tab X, no events")
        #expect(TimelineText.totalEvents([empty]) == 0)
        #expect(TimelineText.totalEvents([]) == 0)
        #expect(TimelineText.outsideWindow(empty) == nil)
        #expect(TimelineText.legendKinds(in: [empty]).isEmpty)
    }

    @Test func `outside events are accounted for in summaries`() {
        let outside = lane([event(.toolStarted, 999), event(.toolFailed, 1301), event(.notification, .nan)])
        #expect(TimelineText.outsideWindow(outside) == "1 earlier, 1 later, 1 without a time")
        #expect(TimelineText.laneSummary(outside, now: now) == "Tab X, 3 events, no events in this window")
        #expect(TimelineText.outsideWindow(lane([event(.notification, .nan)])) == "1 without a time")
        #expect(TimelineText.legendKinds(in: [outside]).isEmpty)
        #expect(TimelineText.totalEvents([outside, outside]) == 6)
    }

    @Test func `markers describe clusters in severity order and use the last time`() throws {
        let lane = lane([
            event(.toolStarted, 1173),
            event(.promptSubmitted, 1176),
            event(.toolFinished, 1180),
            event(.toolStarted, 999),
            event(.notification, 1301),
        ])
        let marker = try #require(lane.markers.first)
        #expect(TimelineText.markerDescription(marker, now: now) == "3 events: 1 Prompt, 2 Tool, 2 minutes ago")
        #expect(TimelineText.markerHelp(marker, timeZone: .gmt, locale: Locale(identifier: "en_GB")) == "3 events: 1 Prompt, 2 Tool, 00:19:33 to 00:19:40")
        #expect(TimelineText.laneSummary(lane, now: now) == "Tab X, 5 events, last: 3 events, most severe prompt, 2 minutes ago")
        #expect(TimelineText.legendKinds(in: [lane]) == [.prompt, .tool])
        #expect(TimelineText.totalEvents([lane]) == 5)
        let single = try #require(self.lane([event(.toolStarted, 1180)]).markers.first)
        #expect(TimelineText.markerDescription(single, now: now) == "Tool, 2 minutes ago")
        #expect(TimelineText.markerHelp(single, timeZone: .gmt, locale: Locale(identifier: "en_GB")) == "Tool, 00:19:40")
    }

    @Test func `clock help uses twenty four hour time in a twelve hour locale`() throws {
        let marker = try #require(lane([event(.toolStarted, 1180)]).markers.first)
        let zone = try #require(TimeZone(secondsFromGMT: -3600))
        #expect(TimelineText.markerHelp(marker, timeZone: zone, locale: Locale(identifier: "en_US")) == "Tool, 23:19:40")
    }

    private func event(_ kind: ActivityEvent.Kind, _ seconds: TimeInterval) -> ActivityEvent {
        ActivityEvent(timestamp: Date(timeIntervalSince1970: seconds), kind: kind)
    }

    private func lane(_ events: [ActivityEvent]) -> TimelineLane {
        TimelineModel(
            tabs: [TimelineTab(id: UUID(), title: "Tab X", events: events)],
            window: TimelineWindow(end: now, scale: .default),
            trackWidth: 1000,
        ).lanes[0]
    }
}
