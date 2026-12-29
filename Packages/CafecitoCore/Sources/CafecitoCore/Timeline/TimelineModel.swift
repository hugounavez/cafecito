import Foundation

public struct TimelineTab: Sendable, Equatable {
    public let id: UUID
    public let title: String
    public let events: [ActivityEvent]

    public init(id: UUID, title: String, events: [ActivityEvent]) {
        self.id = id
        self.title = title
        self.events = events
    }

    public struct History: Sendable, Equatable {
        public let count: Int
        public let earliest: Date?
    }

    public static func history(in tabs: [TimelineTab]) -> History {
        var count = 0
        var earliest: Date?
        for tab in tabs {
            count += tab.events.count
            for event in tab.events where event.timestamp.timeIntervalSinceReferenceDate.isFinite {
                earliest = min(earliest ?? event.timestamp, event.timestamp)
            }
        }
        return History(count: count, earliest: earliest)
    }
}

public enum TimelineKind: Int, Sendable, Equatable, CaseIterable, Comparable {
    case other
    case tool
    case subagent
    case prompt
    case stop
    case attention
    case toolFailed

    public var severity: Int { rawValue }

    public static func < (lhs: TimelineKind, rhs: TimelineKind) -> Bool {
        lhs.severity < rhs.severity
    }

    public init(_ kind: ActivityEvent.Kind) {
        self = switch kind {
        case .promptSubmitted: .prompt
        case .toolStarted, .toolFinished: .tool
        case .toolFailed: .toolFailed
        case .permissionRequested, .notification: .attention
        case .subagentStarted, .subagentStopped: .subagent
        case .turnFinished, .sessionEnded: .stop
        case .sessionStarted, .compactionStarted, .unknown: .other
        }
    }
}

public struct TimelineWindow: Sendable, Equatable {
    public let end: Date
    public let scale: TimelineScale
    public var start: Date { end.addingTimeInterval(-scale.span) }

    public init(end: Date, scale: TimelineScale) {
        self.end = end.timeIntervalSinceReferenceDate.isFinite ? end : Date(timeIntervalSinceReferenceDate: 0)
        self.scale = scale
    }

    public static func following(_ scale: TimelineScale, clock: any TimeSource) -> TimelineWindow {
        TimelineWindow(end: clock.now(), scale: scale)
    }

    public func position(of date: Date) -> Double {
        date.timeIntervalSince(start) / scale.span
    }
}

public struct TimelineMarker: Sendable, Equatable, Identifiable {
    public let time: Date
    public let lastTime: Date
    public let position: Double
    public let kind: TimelineKind
    public let count: Int
    public let kinds: [TimelineKind: Int]
    public let index: Int
    public let eventIndices: [Int]
    public var id: Int { eventIndices[0] }
    public var isCluster: Bool { count > 1 }
}

public struct TimelineLane: Sendable, Equatable, Identifiable {
    public var id: UUID { tabID }
    public let tabID: UUID
    public let title: String
    public let markers: [TimelineMarker]
    public let earlierCount: Int
    public let laterCount: Int
    public let unplacedCount: Int
}

public struct TimelineModel: Sendable, Equatable {
    public let window: TimelineWindow
    public let lanes: [TimelineLane]
    public let ticks: [TimelineTick]

    public static let minMarkerSpacing: Double = 24

    public init(
        tabs: [TimelineTab],
        window: TimelineWindow,
        trackWidth: Double,
        minMarkerSpacing: Double = Self.minMarkerSpacing,
    ) {
        self.window = window
        let mergeDistance = trackWidth.isFinite && trackWidth > 0 && minMarkerSpacing.isFinite && minMarkerSpacing >= 0
            ? window.scale.span * minMarkerSpacing / trackWidth
            : 0
        lanes = tabs.map { Self.lane(for: $0, window: window, mergeDistance: mergeDistance) }
        ticks = window.scale.ticks(endingAt: window.end)
    }

    public static func following(
        tabs: [TimelineTab],
        scale: TimelineScale,
        clock: any TimeSource,
        trackWidth: Double,
    ) -> TimelineModel {
        TimelineModel(tabs: tabs, window: .following(scale, clock: clock), trackWidth: trackWidth)
    }

    /// O(n) filtering, O(k log k) stable sorting, and O(k) clustering for k in-window events.
    private static func lane(for tab: TimelineTab, window: TimelineWindow, mergeDistance: TimeInterval) -> TimelineLane {
        var earlierCount = 0
        var laterCount = 0
        var unplacedCount = 0
        var events: [(index: Int, event: ActivityEvent)] = []
        let start = window.start
        for (position, event) in tab.events.enumerated() {
            if !event.timestamp.timeIntervalSinceReferenceDate.isFinite {
                unplacedCount += 1
            } else if event.timestamp < start {
                earlierCount += 1
            } else if event.timestamp > window.end {
                laterCount += 1
            } else {
                events.append((position, event))
            }
        }
        let ordered = events.sorted {
            $0.event.timestamp == $1.event.timestamp ? $0.index < $1.index : $0.event.timestamp < $1.event.timestamp
        }
        return TimelineLane(
            tabID: tab.id,
            title: tab.title,
            markers: markers(for: ordered, window: window, mergeDistance: mergeDistance),
            earlierCount: earlierCount,
            laterCount: laterCount,
            unplacedCount: unplacedCount,
        )
    }

    private static func markers(
        for events: [(index: Int, event: ActivityEvent)],
        window: TimelineWindow,
        mergeDistance: TimeInterval,
    ) -> [TimelineMarker] {
        var markers: [TimelineMarker] = []
        var first = 0
        while first < events.count {
            let time = events[first].event.timestamp
            var kind = TimelineKind(events[first].event.kind)
            var kinds = [kind: 1]
            var next = first + 1
            while next < events.count, events[next].event.timestamp.timeIntervalSince(time) <= mergeDistance {
                let nextKind = TimelineKind(events[next].event.kind)
                if nextKind > kind { kind = nextKind }
                kinds[nextKind, default: 0] += 1
                next += 1
            }
            markers.append(TimelineMarker(
                time: time,
                lastTime: events[next - 1].event.timestamp,
                position: min(1, max(0, window.position(of: time))),
                kind: kind,
                count: next - first,
                kinds: kinds,
                index: markers.count,
                eventIndices: events[first ..< next].map(\.index),
            ))
            first = next
        }
        return markers
    }
}
