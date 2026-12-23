@testable import CafecitoCore
import Foundation
import Testing

@Suite("AttentionPolicy")
struct AttentionPolicyTests {
    private let start = Date(timeIntervalSince1970: 1000)

    private func event(_ kind: ActivityEvent.Kind, at offset: TimeInterval, type: String? = nil, interrupt: Bool? = nil) -> ActivityEvent {
        ActivityEvent(timestamp: start.addingTimeInterval(offset), kind: kind, isInterrupt: interrupt, notificationType: type)
    }

    private func reason(_ events: [ActivityEvent], at offset: TimeInterval = 1, foreground: Bool = false) -> AttentionReason? {
        var policy = AttentionPolicy(startedAt: start)
        return policy.reason(for: events, now: start.addingTimeInterval(offset), isTabInForeground: foreground)
    }

    @Test func `events that need attention map to a reason`() {
        #expect(reason([event(.permissionRequested, at: 1)]) == .permissionRequested)
        #expect(reason([event(.notification, at: 1, type: "permission_prompt")]) == .permissionRequested)
        #expect(reason([event(.notification, at: 1, type: "idle_prompt")]) == .needsInput)
        #expect(reason([event(.turnFinished, at: 1)]) == .turnFinished)
        #expect(reason([event(.toolFailed, at: 1)]) == .toolFailed)
    }

    @Test func `other events and notification types are ignored`() {
        let ignored: [ActivityEvent] = [
            event(.promptSubmitted, at: 1), event(.toolStarted, at: 1), event(.toolFinished, at: 1),
            event(.sessionStarted, at: 1), event(.sessionEnded, at: 1), event(.compactionStarted, at: 1),
            event(.unknown("x"), at: 1), event(.notification, at: 1, type: "auth_success"), event(.notification, at: 1),
        ]
        #expect(reason(ignored) == nil)
    }

    @Test func `an interrupted tool does not notify`() {
        #expect(reason([event(.toolFailed, at: 1, interrupt: true)]) == nil)
        #expect(reason([event(.toolFailed, at: 1, interrupt: false)]) == .toolFailed)
    }

    @Test func `a tool that failed inside a subagent does not notify`() {
        let failed = ActivityEvent(timestamp: Date(timeIntervalSince1970: 1), kind: .toolFailed, agentID: "s1")
        #expect(reason([failed]) == nil)
        #expect(reason([event(.subagentStarted, at: 1), event(.subagentStopped, at: 1)]) == nil)
    }

    @Test func `events from before the tab started are never notified`() {
        #expect(reason([event(.turnFinished, at: -1)]) == nil)
    }

    @Test func `stale events are never notified`() {
        #expect(reason([event(.turnFinished, at: 1)], at: 100) == nil)
    }

    @Test func `no notification while the tab is in the foreground`() {
        #expect(reason([event(.permissionRequested, at: 1)], foreground: true) == nil)
    }

    @Test func `a foreground event does not use up the rate limit`() {
        var policy = AttentionPolicy(startedAt: start)
        let first = policy.reason(for: [event(.turnFinished, at: 1)], now: start.addingTimeInterval(1), isTabInForeground: true)
        let second = policy.reason(for: [event(.turnFinished, at: 2)], now: start.addingTimeInterval(2), isTabInForeground: false)
        #expect(first == nil)
        #expect(second == .turnFinished)
    }

    @Test func `the same reason is rate limited and then allowed again`() {
        var policy = AttentionPolicy(startedAt: start)
        func ask(_ at: TimeInterval) -> AttentionReason? {
            policy.reason(for: [event(.turnFinished, at: at)], now: start.addingTimeInterval(at), isTabInForeground: false)
        }
        #expect(ask(1) == .turnFinished)
        #expect(ask(20) == nil)
        #expect(ask(31) == .turnFinished)
    }

    @Test func `different reasons are limited separately`() {
        var policy = AttentionPolicy(startedAt: start)
        let first = policy.reason(for: [event(.turnFinished, at: 1)], now: start.addingTimeInterval(1), isTabInForeground: false)
        let second = policy.reason(for: [event(.permissionRequested, at: 2)], now: start.addingTimeInterval(2), isTabInForeground: false)
        #expect(first == .turnFinished)
        #expect(second == .permissionRequested)
    }

    @Test func `a permission request and its notification count once`() {
        var policy = AttentionPolicy(startedAt: start)
        let batch = [event(.permissionRequested, at: 1), event(.notification, at: 1, type: "permission_prompt")]
        #expect(policy.reason(for: batch, now: start.addingTimeInterval(1), isTabInForeground: false) == .permissionRequested)
        #expect(policy.reason(for: [event(.notification, at: 2, type: "permission_prompt")], now: start.addingTimeInterval(2), isTabInForeground: false) == nil)
    }

    @Test func `a batch gives only the most urgent reason`() {
        let batch = [event(.toolFailed, at: 1), event(.turnFinished, at: 1), event(.permissionRequested, at: 1)]
        #expect(reason(batch) == .permissionRequested)
    }

    @Test func `a limited urgent reason lets the next one through`() {
        var policy = AttentionPolicy(startedAt: start)
        _ = policy.reason(for: [event(.permissionRequested, at: 1)], now: start.addingTimeInterval(1), isTabInForeground: false)
        let batch = [event(.permissionRequested, at: 2), event(.turnFinished, at: 2)]
        #expect(policy.reason(for: batch, now: start.addingTimeInterval(2), isTabInForeground: false) == .turnFinished)
    }

    @Test func `the text is generic and never carries event content`() {
        let tab = UUID()
        for reason in AttentionReason.allCases {
            let alert = AttentionAlert(reason: reason, tab: tab)
            #expect(alert.title == "Cafecito")
            #expect(alert.body == reason.message)
            #expect(alert.body.hasPrefix("A tab") || alert.body.hasPrefix("A tool"))
        }
    }
}
