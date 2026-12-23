import Foundation

public struct FeedRowText: Sendable, Equatable {
    private let content: ActivityFeed.Row.Content

    public var title: String {
        switch content {
        case let .event(event): Self.title(of: event)
        case let .toolCall(call): call.toolName ?? "Unknown tool"
        case let .delegation(delegation): delegation.agentType.map { "Subagent: \($0)" } ?? "Subagent"
        case let .quiet(duration): Self.quiet(duration)
        }
    }

    public var subtitle: String? {
        switch content {
        case let .toolCall(call): Self.summary(of: call)
        case let .delegation(delegation): Self.summary(of: delegation)
        case .event, .quiet: nil
        }
    }

    public init(_ content: ActivityFeed.Row.Content) {
        self.content = content
    }

    public static func quiet(_ duration: TimeInterval) -> String {
        "No events for \(Self.duration(duration))"
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        guard seconds >= 1 else { return "\(Int(max(seconds, 0) * 1000)) ms" }
        guard seconds >= 10 else { return "\((seconds * 10).rounded(.down) / 10) s" }
        let total = Int(seconds)
        if total < 60 { return "\(total) s" }
        if total < 3600 { return joined(total / 60, "min", total % 60, "s") }
        return joined(total / 3600, "h", total % 3600 / 60, "min")
    }

    private static func joined(_ large: Int, _ largeUnit: String, _ small: Int, _ smallUnit: String) -> String {
        small == 0 ? "\(large) \(largeUnit)" : "\(large) \(largeUnit) \(small) \(smallUnit)"
    }

    private static func title(of event: ActivityEvent) -> String {
        switch event.kind {
        case .compactionStarted: "Compaction started"
        case .notification: notification(event.notificationType)
        case .permissionRequested: event.toolName.map { "Permission requested for \($0)" } ?? "Permission requested"
        case .promptSubmitted: "Prompt submitted"
        case .sessionEnded: "Session ended"
        case .sessionStarted: "Session started"
        case .subagentStarted: "Subagent started, linked: no"
        case .subagentStopped: "Subagent stopped, linked: no"
        case .toolFailed: "Tool failed"
        case .toolFinished: "Tool finished"
        case .toolStarted: "Tool started"
        case .turnFinished: "Turn finished"
        case let .unknown(name): "Unknown event: \(name)"
        }
    }

    private static func notification(_ type: String?) -> String {
        guard let type, !type.isEmpty else { return "Notification" }
        return "Notification: \(type.replacing("_", with: " "))"
    }

    private static func summary(of call: ToolCall) -> String {
        let outcome = switch call.outcome {
        case .running: "Running"
        case .succeeded: "Finished"
        case .failed: "Failed"
        case .interrupted: "Interrupted"
        case .noResult: "No result"
        }
        guard let seconds = seconds(of: call) else { return outcome }
        return "\(outcome) in \(duration(seconds))"
    }

    private static func summary(of delegation: Delegation) -> String {
        let status = switch delegation.status {
        case .running: "Running"
        case .finished: "Finished"
        case .failed: "Failed"
        case .interrupted: "Interrupted"
        case .noResult: "No result"
        }
        let count = delegation.toolCallCount
        let link = switch delegation.link {
        case .confirmed: "linked by agent id"
        case .inferred: "linked by order"
        case .unlinked: "not linked"
        }
        let first = delegation.seconds.map { "\(status) in \(duration($0))" } ?? status
        return [first, count == 1 ? "1 tool call" : "\(count) tool calls", link].joined(separator: ", ")
    }

    private static func seconds(of call: ToolCall) -> TimeInterval? {
        if let milliseconds = call.durationMS { return TimeInterval(milliseconds) / 1000 }
        guard let resolvedAt = call.resolvedAt, resolvedAt > call.firstSeenAt else { return nil }
        return resolvedAt.timeIntervalSince(call.firstSeenAt)
    }
}
