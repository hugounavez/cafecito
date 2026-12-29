import Foundation

public enum AttentionReason: Sendable, Equatable, Hashable, CaseIterable {
    case permissionRequested
    case needsInput
    case toolFailed
    case turnFinished
}

public extension AttentionReason {
    var message: String {
        switch self {
        case .permissionRequested: "A tab is waiting for permission"
        case .needsInput: "A tab is waiting for you"
        case .toolFailed: "A tool failed in a tab"
        case .turnFinished: "A tab finished its turn"
        }
    }

    var minimumInterval: TimeInterval {
        switch self {
        case .permissionRequested, .needsInput: 5
        case .turnFinished: 30
        case .toolFailed: 60
        }
    }

    fileprivate var priority: Int {
        switch self {
        case .permissionRequested: 0
        case .needsInput: 1
        case .turnFinished: 2
        case .toolFailed: 3
        }
    }
}

public struct AttentionAlert: Sendable, Equatable {
    public static let title = "Cafecito"

    public let reason: AttentionReason
    public let tab: UUID

    public init(reason: AttentionReason, tab: UUID) {
        self.reason = reason
        self.tab = tab
    }

    public var title: String { Self.title }
    public var body: String { reason.message }
}

public struct AttentionPolicy: Sendable {
    public static let maximumEventAge: TimeInterval = 30

    private var lastSent: [AttentionReason: Date] = [:]
    private let startedAt: Date

    public init(startedAt: Date) {
        self.startedAt = startedAt
    }

    public mutating func reason(for events: [ActivityEvent], now: Date, isTabInForeground: Bool) -> AttentionReason? {
        let candidates = Set(events.compactMap { fresh($0, now: now) ? Self.reason(of: $0) : nil })
        guard !candidates.isEmpty else { return nil }
        let due = candidates.filter { reason in
            lastSent[reason].map { now.timeIntervalSince($0) >= reason.minimumInterval } ?? true
        }
        guard !isTabInForeground, let chosen = due.min(by: { $0.priority < $1.priority }) else { return nil }
        lastSent[chosen] = now
        return chosen
    }

    private func fresh(_ event: ActivityEvent, now: Date) -> Bool {
        event.timestamp >= startedAt && now.timeIntervalSince(event.timestamp) <= Self.maximumEventAge
    }

    private static func reason(of event: ActivityEvent) -> AttentionReason? {
        switch event.kind {
        case .permissionRequested: .permissionRequested
        case .notification: notificationReason(event.notificationType)
        case .turnFinished: .turnFinished
        case .toolFailed: event.isInterrupt == true || event.agentID != nil ? nil : .toolFailed
        case .compactionStarted, .promptSubmitted, .sessionEnded, .sessionStarted, .subagentStarted, .subagentStopped,
             .toolFinished, .toolStarted, .unknown: nil
        }
    }

    private static func notificationReason(_ type: String?) -> AttentionReason? {
        switch type {
        case "permission_prompt": .permissionRequested
        case "idle_prompt", "elicitation_dialog": .needsInput
        default: nil
        }
    }
}

public enum NotificationAuthorization: Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
}

@MainActor
public protocol AttentionNotificationCenter: AnyObject {
    func authorization() async -> NotificationAuthorization
    func requestAuthorization() async throws -> Bool
    func post(_ alert: AttentionAlert) async throws
    func setTapHandler(_ handler: @escaping @MainActor (UUID) -> Void)
}
