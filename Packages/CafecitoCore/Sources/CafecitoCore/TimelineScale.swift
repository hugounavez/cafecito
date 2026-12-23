import Foundation

public struct TimelineScale: Sendable, Hashable {
    public let span: TimeInterval
    public let tickInterval: TimeInterval

    public static let spans: [TimeInterval] = [30, 60, 300, 900, 3600, 21600, 86400]
    public static let tickLadder: [TimeInterval] = [1, 5, 15, 30, 60, 300, 900, 1800, 3600, 10800, 21600, 86400]
    public static let maxTicks = 8
    public static let minSpan: TimeInterval = 1
    public static let maxSpan: TimeInterval = 8 * 86400
    public static let `default` = TimelineScale(span: 300)

    public init(span: TimeInterval) {
        let validSpan = span.isFinite && span > 0 ? min(max(span, Self.minSpan), Self.maxSpan) : Self.spans[0]
        self.span = validSpan
        tickInterval = Self.tickLadder.first { validSpan / $0 <= Double(Self.maxTicks) }
            ?? Self.tickLadder[Self.tickLadder.count - 1]
    }

    public func zoomedIn() -> TimelineScale {
        Self.spans.last { $0 < span }.map { TimelineScale(span: $0) } ?? self
    }

    public func zoomedOut() -> TimelineScale {
        Self.spans.first { $0 > span }.map { TimelineScale(span: $0) } ?? self
    }

    public func ticks(endingAt end: Date) -> [TimelineTick] {
        guard end.timeIntervalSinceReferenceDate.isFinite else { return [] }
        var ticks: [TimelineTick] = []
        var offset: TimeInterval = 0
        while offset <= span {
            ticks.append(TimelineTick(
                date: end.addingTimeInterval(-offset),
                secondsBeforeEnd: offset,
                position: (span - offset) / span,
                label: Self.relativeLabel(secondsBeforeEnd: offset),
            ))
            offset += tickInterval
        }
        return ticks.reversed()
    }

    // Relative labels stay independent of time zones and daylight saving time.
    public static func relativeLabel(secondsBeforeEnd: TimeInterval) -> String {
        let rounded = secondsBeforeEnd.rounded()
        guard rounded.isFinite, rounded > 0, rounded < Double(Int.max) else { return "now" }
        let seconds = Int(rounded)
        let days = seconds / 86400
        let hours = seconds / 3600 % 24
        let minutes = seconds / 60 % 60
        let remainder = seconds % 60
        var parts: [String] = []
        if days > 0 { parts.append("\(days)d") }
        if hours > 0 { parts.append("\(hours)h") }
        if minutes > 0 { parts.append("\(minutes)m") }
        if remainder > 0 { parts.append("\(remainder)s") }
        return "-" + parts.joined(separator: " ")
    }
}

public struct TimelineTick: Sendable, Equatable {
    public let date: Date
    public let secondsBeforeEnd: TimeInterval
    public let position: Double
    public let label: String

    public init(date: Date, secondsBeforeEnd: TimeInterval, position: Double, label: String) {
        self.date = date
        self.secondsBeforeEnd = secondsBeforeEnd
        self.position = position
        self.label = label
    }

    public func relative(to now: Date) -> TimelineTick {
        let offset = now.timeIntervalSince(date)
        return TimelineTick(
            date: date,
            secondsBeforeEnd: secondsBeforeEnd,
            position: position,
            label: TimelineScale.relativeLabel(secondsBeforeEnd: offset),
        )
    }
}

extension TimelineScale {
    public static let pickerSpans = [60, 300, 900, 3600].map { TimelineScale(span: $0) }
    public static let defaultWindow = TimelineScale(span: 900)

    public func refreshInterval(trackWidth: Double) -> TimeInterval {
        guard trackWidth.isFinite, trackWidth > 0 else { return 1 }
        return max(1, span / trackWidth)
    }

    public var pickerLabel: String {
        String(Self.relativeLabel(secondsBeforeEnd: span).dropFirst())
    }
}
