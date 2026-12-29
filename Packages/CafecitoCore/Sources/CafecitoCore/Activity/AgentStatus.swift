public enum AgentStatus: Sendable, Equatable {
    case noSession
    case unknown
    case idle
    case running
    case failed
    case ended
}

public extension AgentStatus {
    func applying(_ event: ActivityEvent) -> AgentStatus {
        guard event.agentID == nil else { return self }
        return switch event.kind {
        case .sessionStarted, .turnFinished: .idle
        case .toolStarted: .running
        case .toolFailed: .failed
        case .sessionEnded: .ended
        case .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .subagentStarted, .subagentStopped, .toolFinished, .unknown: self
        }
    }

    static func project(_ events: [ActivityEvent]) -> AgentStatus {
        events.reduce(.noSession) { status, event in status.applying(event) }
    }
}
