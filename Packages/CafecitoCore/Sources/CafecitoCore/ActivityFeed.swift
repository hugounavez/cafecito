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
            case delegation(Delegation)
            case quiet(TimeInterval)

            public var isFailedToolCall: Bool {
                switch self {
                case let .toolCall(call): call.outcome == .failed
                case let .delegation(delegation): delegation.status == .failed
                case .event, .quiet: false
                }
            }

            var agentID: String? {
                switch self {
                case let .event(event): event.agentID
                case let .toolCall(call): call.agentID
                case let .delegation(delegation): delegation.call.agentID
                case .quiet: nil
                }
            }
        }

        public let id: ID
        public let content: Content
        public let laneDepth: Int
        public let laneLabel: String?
    }

    public struct Rows: RandomAccessCollection, Sendable {
        fileprivate let feed: ActivityFeed

        public var startIndex: Int { 0 }
        public var endIndex: Int { feed.entries.count }

        public subscript(position: Int) -> Row {
            let content: Row.Content = switch feed.entries[position] {
            case let .event(event): .event(event)
            case let .toolCall(index): .toolCall(feed.toolCalls.all[index])
            case let .delegation(index):
                .delegation(feed.delegation(at: index))
            case let .quiet(duration): .quiet(duration)
            }
            let agentID = content.agentID
            return Row(
                id: Row.ID(generation: feed.generation, position: position),
                content: content,
                laneDepth: feed.runs.depth(of: agentID),
                laneLabel: feed.runs.lane(agentID: agentID)?.agentType,
            )
        }
    }

    private enum Entry: Sendable, Equatable {
        case event(ActivityEvent)
        case toolCall(Int)
        case delegation(Int)
        case quiet(TimeInterval)
    }

    public static let defaultQuietThreshold: TimeInterval = 3 * 60

    private let quietThreshold: TimeInterval
    private var entries: [Entry] = []
    private var toolCalls = ToolCalls()
    private var runs = AgentRuns()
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
        runs.apply(event)
        switch event.kind {
        case .toolStarted, .toolFinished, .toolFailed:
            if toolCalls.all.count > callCount {
                let isDelegation = toolCalls.all[callCount].toolName == ActivityEvent.agentToolName
                entries.append(isDelegation ? .delegation(callCount) : .toolCall(callCount))
            }
        case .subagentStarted, .subagentStopped:
            if runs.lane(agentID: event.agentID)?.link ?? .unlinked == .unlinked {
                entries.append(.event(event))
            }
        case .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .sessionEnded,
             .sessionStarted, .turnFinished, .unknown:
            entries.append(.event(event))
        }
    }

    private func delegation(at index: Int) -> Delegation {
        let call = toolCalls.all[index]
        return Delegation(call: call, lane: runs.lane(delegatedBy: call.toolUseID))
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
