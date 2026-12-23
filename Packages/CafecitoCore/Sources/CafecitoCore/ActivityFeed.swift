import Foundation

public struct ActivityFeed: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public struct ID: Sendable, Hashable {
            let generation: Int
            let position: Int
        }

        public enum Content: Sendable, Equatable {
            case event(ActivityEvent)
            case toolCall(ToolCall)
            case quiet(TimeInterval)

            public var isFailedToolCall: Bool {
                guard case let .toolCall(call) = self else { return false }
                return call.outcome == .failed
            }
        }

        public let id: ID
        public let content: Content
    }

    public struct Rows: RandomAccessCollection, Sendable {
        fileprivate let feed: ActivityFeed

        public var startIndex: Int { 0 }
        public var endIndex: Int { feed.entries.count }

        public subscript(position: Int) -> Row {
            let content: Row.Content = switch feed.entries[position] {
            case let .event(event): .event(event)
            case let .toolCall(index): .toolCall(feed.toolCalls.all[index])
            case let .quiet(duration): .quiet(duration)
            }
            return Row(id: Row.ID(generation: feed.generation, position: position), content: content)
        }
    }

    private enum Entry: Sendable, Equatable {
        case event(ActivityEvent)
        case toolCall(Int)
        case quiet(TimeInterval)
    }

    public static let defaultQuietThreshold: TimeInterval = 3 * 60

    private let quietThreshold: TimeInterval
    private var entries: [Entry] = []
    private var toolCalls = ToolCalls()
    private var lastEvent: ActivityEvent?
    private var generation = 0

    public var rows: Rows {
        Rows(feed: self)
    }

    public init(quietThreshold: TimeInterval = Self.defaultQuietThreshold) {
        self.quietThreshold = quietThreshold
    }

    public func row(id: Row.ID) -> Row? {
        rows.indices.contains(id.position) && id.generation == generation ? rows[id.position] : nil
    }

    public mutating func apply(contentsOf events: [ActivityEvent]) {
        for event in events {
            apply(event)
        }
    }

    public mutating func apply(_ event: ActivityEvent) {
        if let quiet = quietDuration(until: event.timestamp) {
            entries.append(.quiet(quiet))
        }
        lastEvent = event
        let callCount = toolCalls.all.count
        toolCalls.apply(event)
        switch event.kind {
        case .toolStarted, .toolFinished, .toolFailed:
            if toolCalls.all.count > callCount {
                entries.append(.toolCall(callCount))
            }
        case .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .sessionEnded,
             .sessionStarted, .turnFinished, .unknown:
            entries.append(.event(event))
        }
    }

    public func ongoingQuiet(at now: Date) -> TimeInterval? {
        if lastEvent?.kind == .sessionEnded, !toolCalls.hasRunning { return nil }
        return quietDuration(until: now)
    }

    public mutating func reset() {
        let next = generation + 1
        self = ActivityFeed(quietThreshold: quietThreshold)
        generation = next
    }

    private func quietDuration(until date: Date) -> TimeInterval? {
        guard let lastEvent else { return nil }
        let duration = date.timeIntervalSince(lastEvent.timestamp)
        return duration >= quietThreshold ? duration : nil
    }
}
