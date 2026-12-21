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
        switch event.kind {
        case .sessionStarted, .turnFinished: .idle
        case .toolStarted: .running
        case .toolFailed: .failed
        case .sessionEnded: .ended
        case .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .toolFinished, .unknown: self
        }
    }

    static func project(_ events: [ActivityEvent]) -> AgentStatus {
        events.reduce(.noSession) { status, event in status.applying(event) }
    }
}
