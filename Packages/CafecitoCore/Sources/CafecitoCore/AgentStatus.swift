public enum AgentStatus: Sendable, Equatable {
    case noSession
    case idle
    case running
    case failed
    case ended
}

extension AgentStatus {
    public static func project(_ events: [ActivityEvent]) -> AgentStatus {
        events.reduce(.noSession) { status, event in status.applying(event) }
    }

    func applying(_ event: ActivityEvent) -> AgentStatus {
        switch event.kind {
        case .sessionStarted, .turnFinished: .idle
        case .toolStarted: .running
        case .toolFailed: .failed
        case .sessionEnded: .ended
        case .unknown: self
        }
    }
}
