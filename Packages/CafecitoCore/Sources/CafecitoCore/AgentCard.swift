import Foundation

public struct AgentCard: Sendable, Equatable {
    public enum State: Int, Sendable, Equatable, CaseIterable, Comparable {
        case waiting
        case failed
        case working
        case done
        case idle
        case noSession

        public static func < (lhs: State, rhs: State) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var isActive: Bool {
            self == .waiting || self == .failed || self == .working
        }

        public var needsAttention: Bool {
            self == .waiting || self == .failed
        }
    }

    public let state: State
    public let latestAction: String?
    public let subagentCount: Int
    public let lastEventAt: Date?

    public init(state: State, latestAction: String? = nil, subagentCount: Int = 0, lastEventAt: Date? = nil) {
        self.state = state
        self.latestAction = latestAction
        self.subagentCount = subagentCount
        self.lastEventAt = lastEventAt
    }

    public static let empty = AgentCard(state: .noSession)

    public static func project(_ events: [ActivityEvent]) -> AgentCard {
        guard !events.isEmpty else { return .empty }
        var status = AgentStatus.noSession
        var isWaiting = false
        var turnFinished = false
        var pending: [(id: String, event: ActivityEvent)] = []
        for event in events {
            if event.agentID != nil {
                switch event.kind {
                case .toolStarted, .toolFinished, .toolFailed: isWaiting = false
                default: isWaiting = isWaiting || asksForUser(event)
                }
            } else {
                status = status.applying(event)
                isWaiting = waits(after: event, was: isWaiting)
                turnFinished = event.kind == .turnFinished || (turnFinished && !resumes(event))
            }
            track(event, in: &pending)
        }
        let state: State = if isWaiting {
            .waiting
        } else {
            switch status {
            case .noSession, .unknown: .noSession
            case .failed: .failed
            case .running: .working
            case .ended: .done
            case .idle: turnFinished ? .done : .idle
            }
        }
        return AgentCard(
            state: state,
            latestAction: state == .working ? pending.last.map { describe($0.event) } : nil,
            subagentCount: state.isActive && !turnFinished ? AgentRuns.project(events).lanes.count { $0.outcome == .running } : 0,
            lastEventAt: events.last?.timestamp,
        )
    }

    private static func asksForUser(_ event: ActivityEvent) -> Bool {
        event.kind == .permissionRequested
            || (event.kind == .notification && waitingNotifications.contains(event.notificationType ?? ""))
    }

    private static func waits(after event: ActivityEvent, was waiting: Bool) -> Bool {
        switch event.kind {
        case .permissionRequested: true
        case .notification: waitingNotifications.contains(event.notificationType ?? "") || waiting
        case .compactionStarted, .subagentStarted, .subagentStopped, .unknown: waiting
        case .promptSubmitted, .sessionEnded, .sessionStarted, .toolFailed, .toolFinished, .toolStarted,
             .turnFinished: false
        }
    }

    private static func resumes(_ event: ActivityEvent) -> Bool {
        switch event.kind {
        case .promptSubmitted, .sessionStarted, .toolStarted: true
        case .compactionStarted, .notification, .permissionRequested, .sessionEnded, .subagentStarted,
             .subagentStopped, .toolFailed, .toolFinished, .turnFinished, .unknown: false
        }
    }

    private static let maxActionDetail = 120
    private static let waitingNotifications: Set<String> = ["permission_prompt", "idle_prompt", "elicitation_dialog"]

    private static func track(_ event: ActivityEvent, in pending: inout [(id: String, event: ActivityEvent)]) {
        guard event.agentID == nil else { return }
        switch event.kind {
        case .turnFinished, .promptSubmitted, .sessionStarted, .sessionEnded:
            pending.removeAll()
        default: break
        }
        guard let id = event.toolUseID else { return }
        switch event.kind {
        case .toolStarted:
            pending.removeAll { $0.id == id }
            pending.append((id, event))
        case .toolFinished, .toolFailed:
            pending.removeAll { $0.id == id }
        case .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .sessionEnded,
             .sessionStarted, .subagentStarted, .subagentStopped, .turnFinished, .unknown: break
        }
    }

    private static func describe(_ event: ActivityEvent) -> String {
        let tool = event.toolName ?? "Tool"
        let file = event.detail?.paths?.first.map { URL(fileURLWithPath: $0).lastPathComponent }
        let command = event.detail?.command?.split(separator: "\n").first.map(String.init)
        guard let detail = command ?? file, !detail.isEmpty else { return tool }
        return "\(tool): \(detail.prefix(maxActionDetail))"
    }
}

public extension [AgentCard] {
    func attentionOrder() -> [Int] {
        indices.sorted { lhs, rhs in
            self[lhs].state == self[rhs].state ? lhs < rhs : self[lhs].state < self[rhs].state
        }
    }
}
