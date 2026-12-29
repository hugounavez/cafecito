import CafecitoCore
import Foundation
import Observation

private struct ObservedTab {
    var policy: AttentionPolicy
    let isInForeground: @MainActor () -> Bool
    let select: @MainActor () -> Void
}

@MainActor
@Observable
public final class AttentionNotifier {
    private static let defaultsKey = "attentionNotifications"
    public static let blockedMessage = "Notifications are turned on but macOS is blocking them. Allow Cafecito in System Settings."

    public private(set) var authorization = NotificationAuthorization.notDetermined
    public private(set) var failure: String?
    public private(set) var isEnabled: Bool

    @ObservationIgnored private let center: any AttentionNotificationCenter
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var tabs: [UUID: ObservedTab] = [:]
    @ObservationIgnored private let timeSource: any TimeSource

    public init(
        center: any AttentionNotificationCenter,
        defaults: UserDefaults = .standard,
        timeSource: any TimeSource = SystemTimeSource(),
    ) {
        self.center = center
        self.defaults = defaults
        self.timeSource = timeSource
        isEnabled = defaults.bool(forKey: Self.defaultsKey)
        center.setTapHandler { [weak self] tab in self?.tabs[tab]?.select() }
    }

    public var isBlocked: Bool {
        isEnabled && authorization == .denied
    }

    public func observe(
        _ activity: TabActivity,
        isInForeground: @escaping @MainActor () -> Bool,
        select: @escaping @MainActor () -> Void,
    ) {
        let tab = activity.id
        register(tab: tab, isInForeground: isInForeground, select: select)
        activity.onBatch = { [weak self] batch in self?.handle(batch, tab: tab) }
    }

    public func stopObserving(_ activity: TabActivity) {
        tabs[activity.id] = nil
    }

    func register(tab: UUID, isInForeground: @escaping @MainActor () -> Bool, select: @escaping @MainActor () -> Void) {
        tabs[tab] = ObservedTab(policy: AttentionPolicy(startedAt: timeSource.now()), isInForeground: isInForeground, select: select)
    }

    public func setEnabled(_ enabled: Bool) async {
        failure = nil
        isEnabled = enabled
        defaults.set(enabled, forKey: Self.defaultsKey)
        guard enabled else { return }
        await refreshAuthorization()
        guard isEnabled == enabled, authorization == .notDetermined else { return }
        do {
            let granted = try await center.requestAuthorization()
            guard isEnabled == enabled else { return }
            authorization = granted ? .authorized : .denied
        } catch {
            failure = "Could not ask for notification permission. \(error.localizedDescription)"
        }
    }

    public func refreshAuthorization() async {
        authorization = await center.authorization()
    }

    public func dismissFailure() {
        failure = nil
    }

    func handle(_ batch: EventBatch, tab: UUID) {
        guard isEnabled, !batch.startsOver, var observed = tabs[tab] else { return }
        let reason = observed.policy.reason(for: batch.events, now: timeSource.now(), isTabInForeground: observed.isInForeground())
        guard reason != nil else { return }
        guard authorization == .authorized else {
            if authorization == .denied { failure = Self.blockedMessage }
            return
        }
        tabs[tab] = observed
        if let reason {
            let alert = AttentionAlert(reason: reason, tab: tab)
            Task { await send(alert) }
        }
    }

    private func send(_ alert: AttentionAlert) async {
        do {
            try await center.post(alert)
        } catch {
            failure = "Could not show a notification. \(error.localizedDescription)"
        }
    }
}
