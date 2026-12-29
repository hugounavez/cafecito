import Foundation

public enum TimelineText {
    public static func age(of date: Date, now: Date) -> String {
        let seconds = now.timeIntervalSince(date)
        guard seconds.isFinite, seconds >= 1 else { return "just now" }
        let (quantity, unit): (Double, String) = switch seconds {
        case 0 ..< 60: (seconds, "second")
        case 60 ..< 3600: (seconds / 60, "minute")
        case 3600 ..< 86400: (seconds / 3600, "hour")
        default: (seconds / 86400, "day")
        }
        let count = Int(min(quantity.rounded(.down), Double(Int.max).nextDown))
        return "\(count) \(unit)\(count == 1 ? "" : "s") ago"
    }

    public static func eventCount(_ n: Int) -> String {
        "\(n) event\(n == 1 ? "" : "s")"
    }

    public static func laneSummary(_ lane: TimelineLane, now: Date) -> String {
        let total = totalEvents([lane])
        guard total > 0 else { return "\(lane.title), no events" }
        let summary = "\(lane.title), \(eventCount(total))"
        guard let last = lane.markers.last else { return "\(summary), no events in this window" }
        let ago = age(of: last.lastTime, now: now)
        if last.isCluster {
            return "\(summary), last: \(eventCount(last.count)), most severe \(last.kind.label.lowercased()), \(ago)"
        }
        return "\(summary), last: \(last.kind.label.lowercased()) \(ago)"
    }

    public static func markerDescription(_ marker: TimelineMarker, now: Date) -> String {
        "\(markerTitle(marker)), \(age(of: marker.lastTime, now: now))"
    }

    public static func markerHelp(
        _ marker: TimelineMarker,
        timeZone: TimeZone = .current,
        locale: Locale = .current,
    ) -> String {
        var components = Locale.Components(locale: locale)
        components.hourCycle = .zeroToTwentyThree
        let style = Date.FormatStyle(locale: Locale(components: components), timeZone: timeZone)
            .hour(.twoDigits(amPM: .omitted))
            .minute(.twoDigits)
            .second(.twoDigits)
        let start = marker.time.formatted(style)
        let time = marker.isCluster ? "\(start) to \(marker.lastTime.formatted(style))" : start
        return "\(markerTitle(marker)), \(time)"
    }

    public static func outsideWindow(_ lane: TimelineLane) -> String? {
        var parts: [String] = []
        if lane.earlierCount > 0 { parts.append("\(lane.earlierCount) earlier") }
        if lane.laterCount > 0 { parts.append("\(lane.laterCount) later") }
        if lane.unplacedCount > 0 { parts.append("\(lane.unplacedCount) without a time") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    public static func legendKinds(in lanes: [TimelineLane]) -> [TimelineKind] {
        Set(lanes.flatMap { $0.markers.flatMap(\.kinds.keys) }).sorted(by: >)
    }

    public static func totalEvents(_ lanes: [TimelineLane]) -> Int {
        lanes.reduce(0) { total, lane in
            total + lane.markers.reduce(0) { $0 + $1.count }
                + lane.earlierCount + lane.laterCount + lane.unplacedCount
        }
    }

    private static func markerTitle(_ marker: TimelineMarker) -> String {
        guard marker.isCluster else { return marker.kind.label }
        let kinds = marker.kinds.sorted { $0.key > $1.key }
            .map { "\($0.value) \($0.key.label)" }
        return "\(eventCount(marker.count)): \(kinds.joined(separator: ", "))"
    }
}
