import Foundation

public struct Delegation: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case running
        case finished
        case failed
        case interrupted
        case noResult
    }

    public let call: ToolCall
    public let lane: AgentLane?

    public var agentType: String? {
        lane?.agentType ?? call.spawnedAgentType
    }

    public var link: AgentLane.Link {
        lane?.link ?? .unlinked
    }

    public var toolCallCount: Int {
        lane?.toolCallCount ?? 0
    }

    public var hasReturned: Bool {
        lane?.outcome == .finished
    }

    public var result: String? {
        lane?.result
    }

    public var status: Status {
        switch call.outcome {
        case .failed: .failed
        case .interrupted: .interrupted
        case .running: lane.map(Self.status(of:)) ?? .running
        case .succeeded: lane.map(Self.status(of:)) ?? (call.spawnedAgentID == nil ? .finished : .running)
        case .noResult: lane.map(Self.status(of:)) ?? .noResult
        }
    }

    public var seconds: TimeInterval? {
        if let lane {
            guard let start = lane.startedAt, let stop = lane.stoppedAt, stop >= start else { return nil }
            return stop.timeIntervalSince(start)
        }
        guard status != .running else { return nil }
        if let milliseconds = call.durationMS { return TimeInterval(milliseconds) / 1000 }
        return call.resolvedAt.map { $0.timeIntervalSince(call.firstSeenAt) }
    }

    private static func status(of lane: AgentLane) -> Status {
        switch lane.outcome {
        case .running: .running
        case .finished: .finished
        case .noResult: .noResult
        }
    }

    public init(call: ToolCall, lane: AgentLane?) {
        self.call = call
        self.lane = lane
    }
}
