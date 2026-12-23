import AppKit
import CafecitoCore
import UserNotifications

@MainActor
final class SystemNotificationCenter: NSObject, AttentionNotificationCenter, @preconcurrency UNUserNotificationCenterDelegate {
    private static let tabKey = "tab"

    private var onTap: @MainActor (UUID) -> Void = { _ in }

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func authorization() async -> NotificationAuthorization {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: .authorized
        case .denied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
    }

    func post(_ alert: AttentionAlert) async throws {
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.userInfo = [Self.tabKey: alert.tab.uuidString]
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try await UNUserNotificationCenter.current().add(request)
    }

    func setTapHandler(_ handler: @escaping @MainActor (UUID) -> Void) {
        onTap = handler
    }

    nonisolated func userNotificationCenter(
        _: UNUserNotificationCenter,
        willPresent _: UNNotification,
    ) async -> UNNotificationPresentationOptions {
        [.banner]
    }

    func userNotificationCenter(
        _: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
    ) async {
        guard
            let text = response.notification.request.content.userInfo[Self.tabKey] as? String,
            let tab = UUID(uuidString: text)
        else { return }
        NSApp.activate()
        onTap(tab)
    }
}
