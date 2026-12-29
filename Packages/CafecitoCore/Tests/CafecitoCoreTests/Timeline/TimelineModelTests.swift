@testable import CafecitoCore
import Foundation
import Testing

@Suite("TimelineModel")
struct TimelineModelTests {
    @Test func `each input tab has its own lane in input order`() {
        let sharedID = UUID()
        let tabs: [TimelineTab] = [
            .init(id: sharedID, title: "Same", events: [event(.toolStarted, at: 1010)]),
            .init(id: UUID(), title: "Same", events: []),
            .init(id: sharedID, title: "Other", events: [event(.promptSubmitted, at: 1200)]),
        ]
        let model = TimelineModel(tabs: tabs, window: window, trackWidth: 1000)
        #expect(model.lanes.map(\.tabID) == tabs.map(\.id))
        #expect(model.lanes.map(\.title) == tabs.map(\.title))
        #expect(model.lanes.map { $0.markers.map(\.kind) } == [[.tool], [], [.prompt]])
        #expect(model.lanes.map(\.earlierCount) == [0, 0, 0])
        #expect(model.lanes.map(\.laterCount) == [0, 0, 0])
        #expect(model.lanes.map(\.unplacedCount) == [0, 0, 0])
    }

    @Test func `no tabs produces no lanes`() {
        #expect(TimelineModel(tabs: [], window: window, trackWidth: 1000).lanes.isEmpty)
    }

    @Test func `window boundaries are inclusive and positions are proportional`() {
        let lane = lane(for: [
            event(.toolStarted, at: 1000),
            event(.promptSubmitted, at: 1150),
            event(.turnFinished, at: 1300),
        ])
        #expect(lane.markers.map(\.position) == [0, 0.5, 1])
        #expect(lane.earlierCount == 0)
        #expect(lane.laterCount == 0)
        #expect(lane.markers.map(\.count) == [1, 1, 1])
    }

    @Test func `events outside the window and nonfinite dates are counted separately`() {
        let events = [
            event(.toolStarted, at: 999),
            event(.toolStarted, at: 1000),
            event(.toolFinished, at: 1001),
            event(.promptSubmitted, at: 1300),
            event(.toolFailed, at: 1301),
            event(.toolFailed, at: 1302),
            event(.notification, at: .nan),
            event(.notification, at: .infinity),
            event(.notification, at: -.infinity),
        ]
        let lane = lane(for: events)
        #expect(lane.earlierCount == 1)
        #expect(lane.laterCount == 2)
        #expect(lane.unplacedCount == 3)
        #expect(lane.markers.map(\.time) == [events[1].timestamp, events[3].timestamp])
        #expect(lane.markers.map(\.count) == [2, 1])
        #expect(accountedCount(lane) == events.count)
    }

    @Test func `five thousand deterministic pseudorandom events are all accounted for`() {
        var state: UInt64 = 42
        let events = (0 ..< 5000).map { index in
            // Linear congruential generator using wrapping integer arithmetic.
            state = state &* 6_364_136_223_846_793_005 &+ 1
            let seconds = 900 + Double((state >> 32) % 501)
            let timestamp: TimeInterval = switch index % 127 {
            case 0: .nan
            case 1: .infinity
            case 2: -.infinity
            default: seconds
            }
            return event(.toolStarted, at: timestamp)
        }
        let lane = lane(for: events)
        #expect(lane.earlierCount == events.filter { $0.timestamp.timeIntervalSince1970.isFinite && $0.timestamp < window.start }.count)
        #expect(lane.laterCount == events.filter { $0.timestamp.timeIntervalSince1970.isFinite && $0.timestamp > window.end }.count)
        #expect(lane.unplacedCount == events.filter { !$0.timestamp.timeIntervalSince1970.isFinite }.count)
        #expect(accountedCount(lane) == events.count)
        #expect(lane.markers.map(\.time) == lane.markers.map(\.time).sorted())
        #expect(lane.markers.map(\.index) == Array(lane.markers.indices))
        for marker in lane.markers {
            #expect((0 ... 1).contains(marker.position))
            #expect(marker.kinds.values.reduce(0, +) == marker.count)
        }
    }

    @Test func `out of order events are sorted and equal timestamps cluster`() {
        let first = event(.toolFinished, at: 1100)
        let tied = event(.toolStarted, at: 1100)
        let events = [event(.promptSubmitted, at: 1200), first, event(.sessionStarted, at: 1000), tied]
        let markers = lane(for: events, trackWidth: 0).markers
        #expect(markers.map(\.time) == [events[2].timestamp, first.timestamp, events[0].timestamp])
        #expect(markers.map(\.count) == [1, 2, 1])
        // Both tied event kinds map to .tool, so the original event identity is not observable.
        #expect(markers.map(\.kind) == [.other, TimelineKind(first.kind), .prompt])
        #expect(markers.map(\.kinds) == [[.other: 1], [.tool: 2], [.prompt: 1]])
        #expect(markers.map(\.lastTime) == markers.map(\.time))
    }

    @Test func `events exactly at the merge distance cluster`() {
        let markers = lane(for: [
            event(.toolStarted, at: 1000),
            event(.toolFinished, at: 1009),
        ], trackWidth: 800).markers
        #expect(markers.map(\.count) == [2])
    }

    @Test func `events beyond the merge distance stay separate`() {
        let markers = lane(for: [
            event(.toolStarted, at: 1000),
            event(.toolFinished, at: 1009.5),
        ], trackWidth: 800).markers
        #expect(markers.map(\.count) == [1, 1])
    }

    @Test func `clustering measures from the first event and uses the highest severity`() {
        let events = [
            event(.toolStarted, at: 1000),
            event(.toolFinished, at: 1003),
            event(.toolFailed, at: 1007),
            event(.promptSubmitted, at: 1010),
            event(.permissionRequested, at: 1014),
            event(.sessionEnded, at: 1030),
        ]
        let markers = lane(for: events).markers
        #expect(markers.map(\.time) == [events[0].timestamp, events[3].timestamp, events[5].timestamp])
        #expect(markers.map(\.lastTime) == [events[2].timestamp, events[4].timestamp, events[5].timestamp])
        #expect(markers.map(\.count) == [3, 2, 1])
        #expect(markers.map(\.kind) == [.toolFailed, .attention, .stop])
        #expect(markers.map(\.kinds) == [[.tool: 2, .toolFailed: 1], [.prompt: 1, .attention: 1], [.stop: 1]])
        #expect(markers.map(\.isCluster) == [true, true, false])
        #expect(markers.map(\.index) == [0, 1, 2])
    }

    @Test func `invalid track widths only merge identical timestamps`() {
        let events = [
            event(.toolStarted, at: 1000),
            event(.toolFailed, at: 1000),
            event(.toolFinished, at: 1000.1),
        ]
        for width: Double in [0, -100, .nan, .infinity] {
            #expect(lane(for: events, trackWidth: width).markers.map(\.count) == [2, 1])
        }
    }

    @Test func `zero marker spacing only merges identical timestamps`() {
        let events = [
            event(.toolStarted, at: 1000),
            event(.toolFailed, at: 1000),
            event(.toolFinished, at: 1000.1),
        ]
        #expect(lane(for: events, minMarkerSpacing: 0).markers.map(\.count) == [2, 1])
    }

    @Test func `zooming changes clustering for the same events`() {
        let tab = TimelineTab(id: UUID(), title: "Tab", events: [
            event(.toolStarted, at: 1250),
            event(.toolFinished, at: 1255),
        ])
        let wide = TimelineModel(tabs: [tab], window: window, trackWidth: 1000)
        let narrowWindow = TimelineWindow(end: window.end, scale: window.scale.zoomedIn())
        let narrow = TimelineModel(tabs: [tab], window: narrowWindow, trackWidth: 1000)
        #expect(wide.lanes.flatMap(\.markers).map(\.count) == [2])
        #expect(narrow.lanes.flatMap(\.markers).map(\.count) == [1, 1])
    }

    @Test func `following uses the injected clock and updates as time moves`() {
        let first = FixedClock(date: Date(timeIntervalSince1970: 1300))
        let second = FixedClock(date: Date(timeIntervalSince1970: 1360))
        let tabs = [TimelineTab(id: UUID(), title: "Tab", events: [event(.toolStarted, at: 1300)])]
        let model = TimelineModel.following(tabs: tabs, scale: .default, clock: first, trackWidth: 1000)
        let moved = TimelineModel.following(tabs: tabs, scale: .default, clock: second, trackWidth: 1000)
        #expect(model.window.end == first.date)
        #expect(model.window.start == first.date.addingTimeInterval(-300))
        #expect(moved.window.end == second.date)
        #expect(moved.window.start == second.date.addingTimeInterval(-300))
        #expect(model.window != moved.window)
        #expect(model.lanes.flatMap(\.markers).map(\.position) == [1])
        #expect(moved.lanes.flatMap(\.markers).map(\.position) == [0.8])
        #expect(model.ticks == model.window.scale.ticks(endingAt: model.window.end))
        #expect(moved.ticks == moved.window.scale.ticks(endingAt: moved.window.end))
    }

    @Test func `non finite window end falls back to a finite window`() {
        let window = TimelineWindow(end: Date(timeIntervalSinceReferenceDate: .nan), scale: .default)
        let model = TimelineModel(tabs: [TimelineTab(id: UUID(), title: "T", events: [event(.toolStarted, at: 1000)])], window: window, trackWidth: 1000)
        #expect(window.end.timeIntervalSinceReferenceDate.isFinite)
        #expect(model.ticks.allSatisfy { $0.date.timeIntervalSinceReferenceDate.isFinite })
        #expect(model.lanes[0].earlierCount + model.lanes[0].laterCount + model.lanes[0].markers.count == 1)
    }

    @Test func `infinite marker spacing only merges identical timestamps`() {
        let markers = lane(for: [event(.toolStarted, at: 1000), event(.toolFinished, at: 1001)], minMarkerSpacing: .infinity).markers
        #expect(markers.map(\.count) == [1, 1])
    }

    @Test func `markers keep the input indices of their events and lanes are identifiable`() {
        let events = [event(.promptSubmitted, at: 1200), event(.toolStarted, at: 1000), event(.toolFinished, at: 1000)]
        let tabID = UUID()
        let model = TimelineModel(tabs: [TimelineTab(id: tabID, title: "A", events: events)], window: window, trackWidth: 1000)
        #expect(model.lanes[0].markers.map(\.eventIndices) == [[1, 2], [0]])
        #expect(model.lanes.map(\.id) == [tabID])
        #expect(model.lanes[0].markers.map(\.id) == [1, 0])
        #expect(TimelineScale.default.ticks(endingAt: Date(timeIntervalSinceReferenceDate: .nan)).isEmpty)
    }

    private var window: TimelineWindow {
        TimelineWindow(end: Date(timeIntervalSince1970: 1300), scale: .default)
    }

    private func event(_ kind: ActivityEvent.Kind, at seconds: TimeInterval) -> ActivityEvent {
        ActivityEvent(timestamp: Date(timeIntervalSince1970: seconds), kind: kind)
    }

    private func lane(
        for events: [ActivityEvent],
        trackWidth: Double = 1000,
        minMarkerSpacing: Double = 24,
    ) -> TimelineLane {
        let tab = TimelineTab(id: UUID(), title: "Tab", events: events)
        return TimelineModel(tabs: [tab], window: window, trackWidth: trackWidth, minMarkerSpacing: minMarkerSpacing).lanes[0]
    }

    private func accountedCount(_ lane: TimelineLane) -> Int {
        lane.markers.map(\.count).reduce(0, +) + lane.earlierCount + lane.laterCount + lane.unplacedCount
    }

    private struct FixedClock: TimeSource {
        let date: Date

        func now() -> Date { date }
    }
}

@Suite("TimelineScale")
struct TimelineScaleTests {
    @Test func `default scale spans five minutes with minute ticks`() {
        #expect(TimelineScale.default.span == 300)
        #expect(TimelineScale.default.tickInterval == 60)
    }

    @Test func `tick interval is the smallest ladder step fitting the tick budget`() {
        for span: TimeInterval in [30, 60, 300, 900, 3600, 21600, 86400] {
            let expected = TimelineScale.tickLadder.first { span / $0 <= 8 }
            #expect(TimelineScale(span: span).tickInterval == expected)
        }
    }

    @Test func `span clamps finite positive values and falls back for invalid values`() {
        for span: TimeInterval in [0, -1, .nan, .infinity, -.infinity] {
            #expect(TimelineScale(span: span).span == 30)
        }
        #expect(TimelineScale(span: 1e12).span == TimelineScale.maxSpan)
        #expect(TimelineScale(span: 0.001).span == TimelineScale.minSpan)
        #expect(TimelineScale(span: TimelineScale.maxSpan).span == TimelineScale.maxSpan)
        #expect(TimelineScale(span: TimelineScale.minSpan).span == TimelineScale.minSpan)
    }

    @Test func `zoom steps follow the supported spans and stop at their ends`() {
        let spans = TimelineScale.spans
        #expect(spans == [30, 60, 300, 900, 3600, 21600, 86400])
        for index in spans.indices {
            let scale = TimelineScale(span: spans[index])
            #expect(scale.zoomedIn().span == spans[max(0, index - 1)])
            #expect(scale.zoomedOut().span == spans[min(spans.count - 1, index + 1)])
            if index > 0 {
                let between = TimelineScale(span: (spans[index - 1] + spans[index]) / 2)
                #expect(between.zoomedIn().span == spans[index - 1])
                #expect(between.zoomedOut().span == spans[index])
            }
        }
        let minimum = TimelineScale(span: TimelineScale.minSpan)
        let maximum = TimelineScale(span: TimelineScale.maxSpan)
        #expect(minimum.zoomedIn() == minimum)
        #expect(minimum.zoomedOut().span == 30)
        #expect(maximum.zoomedOut() == maximum)
        #expect(maximum.zoomedIn().span == 86400)
    }

    @Test func `ticks run from oldest to now at exact relative intervals`() {
        let end = Date(timeIntervalSince1970: 1_772_960_437)
        for span in TimelineScale.spans + [TimelineScale.minSpan, 73, TimelineScale.maxSpan] {
            let scale = TimelineScale(span: span)
            let ticks = scale.ticks(endingAt: end)
            let interval = scale.tickInterval
            let steps = Int(span / interval)
            #expect(ticks.count == steps + 1)
            #expect(ticks.count <= TimelineScale.maxTicks + 1)
            #expect(ticks.map(\.date) == ticks.map(\.date).sorted())
            #expect(ticks.last?.date == end)
            #expect(ticks.last?.label == "now")
            #expect(ticks.last?.position == 1)
            for (step, tick) in ticks.reversed().enumerated() {
                let offset = Double(step) * interval
                #expect(tick.date == end.addingTimeInterval(-offset))
                #expect(tick.secondsBeforeEnd == offset)
                #expect(tick.position == (span - offset) / span)
                #expect((0 ... 1).contains(tick.position))
                #expect(tick.label == TimelineScale.relativeLabel(secondsBeforeEnd: offset))
            }
        }
        #expect(TimelineScale.default.ticks(endingAt: end).map(\.label) == ["-5m", "-4m", "-3m", "-2m", "-1m", "now"])
    }

    @Test func `relative labels express elapsed seconds minutes hours and days`() {
        #expect(TimelineScale.relativeLabel(secondsBeforeEnd: 0) == "now")
        #expect(TimelineScale.relativeLabel(secondsBeforeEnd: 5) == "-5s")
        #expect(TimelineScale.relativeLabel(secondsBeforeEnd: 65) == "-1m 5s")
        #expect(TimelineScale.relativeLabel(secondsBeforeEnd: 3665) == "-1h 1m 5s")
        #expect(TimelineScale.relativeLabel(secondsBeforeEnd: 86400) == "-1d")
    }
}
