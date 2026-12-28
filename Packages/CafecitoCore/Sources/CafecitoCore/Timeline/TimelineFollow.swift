import Foundation

public struct TimelineFollow: Sendable, Equatable {
    public enum Mode: Sendable, Equatable {
        case following
        case browsing(windowEnd: Date)
    }

    public private(set) var mode: Mode = .following
    public private(set) var newEventCount = 0

    private var now: Date
    private var span: TimeInterval
    private var earliest: Date?
    private var knownEventCount: Int
    private let tolerance: TimeInterval

    public init(
        now: Date,
        span: TimeInterval,
        eventCount: Int,
        earliest: Date?,
        tolerance: TimeInterval = 1,
    ) {
        self.now = now.timeIntervalSinceReferenceDate.isFinite ? now : Date(timeIntervalSinceReferenceDate: 0)
        self.span = span.isFinite && span > 0 ? span : TimelineScale.defaultWindow.span
        self.earliest = earliest
        knownEventCount = eventCount
        self.tolerance = tolerance.isFinite && tolerance >= 0 ? tolerance : 1
    }

    public func windowEnd(at now: Date) -> Date {
        switch mode {
        case .following: now.timeIntervalSinceReferenceDate.isFinite ? now : self.now
        case .browsing(let end): end
        }
    }

    public var isFollowing: Bool { mode == .following }

    public var canScrollEarlier: Bool {
        if case .browsing(let end) = mode {
            return end > lowerBound
        }
        return now.timeIntervalSince(lowerBound) > tolerance
    }

    public var canScrollLater: Bool { !isFollowing }

    private var lowerBound: Date {
        guard knownEventCount > 0, let earliest, earliest.timeIntervalSinceReferenceDate.isFinite else {
            return now
        }
        return min(now, earliest.addingTimeInterval(span - span / 10))
    }

    public mutating func scroll(to end: Date) {
        guard end.timeIntervalSinceReferenceDate.isFinite else { return }
        reclamp(end)
    }

    public mutating func scrollEarlier() {
        scroll(to: windowEnd(at: now).addingTimeInterval(-span / 2))
    }

    public mutating func scrollLater() {
        scroll(to: windowEnd(at: now).addingTimeInterval(span / 2))
    }

    public mutating func eventsChanged(count: Int, earliest: Date?) {
        // A later earliest event means older history was dropped, so the count cannot be trusted.
        var earliestMovedLater = false
        if let earliest, let previous = self.earliest { earliestMovedLater = earliest > previous }
        if count < knownEventCount || earliestMovedLater {
            newEventCount = 0
        } else if !isFollowing {
            newEventCount += count - knownEventCount
        }
        knownEventCount = count
        self.earliest = earliest
        if count == 0 {
            jump()
        } else {
            reclamp(windowEnd(at: now))
        }
    }

    public mutating func tick(now: Date) {
        guard now.timeIntervalSinceReferenceDate.isFinite else { return }
        self.now = now
        reclamp(windowEnd(at: now))
    }

    public mutating func jump() {
        mode = .following
        newEventCount = 0
    }

    public mutating func spanChanged(_ span: TimeInterval) {
        guard span.isFinite, span > 0 else { return }
        self.span = span
        reclamp(windowEnd(at: now))
    }

    public func statusLabel(timeText: String) -> String {
        isFollowing ? "Following live" : "Paused at \(timeText)"
    }

    public var jumpTitle: String {
        newEventCount > 0 ? "Jump to latest (\(newEventCount) new)" : "Jump to latest"
    }

    private mutating func reclamp(_ end: Date) {
        let clamped = min(now, max(lowerBound, end))
        if now.timeIntervalSince(clamped) <= tolerance {
            jump()
        } else {
            mode = .browsing(windowEnd: clamped)
        }
    }
}
