import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@MainActor
private final class FakeCenter: AttentionNotificationCenter {
    var status = NotificationAuthorization.notDetermined
    var grants = true
    var requestError: (any Error)?
    var postError: (any Error)?
    private(set) var requests = 0
    private(set) var posted: [AttentionAlert] = []
    private(set) var tapHandler: (@MainActor (UUID) -> Void)?

    func authorization() async -> NotificationAuthorization { status }

    func requestAuthorization() async throws -> Bool {
        requests += 1
        if let requestError { throw requestError }
        status = grants ? .authorized : .denied
        return grants
    }

    func post(_ alert: AttentionAlert) async throws {
        if let postError { throw postError }
        posted.append(alert)
    }

    func setTapHandler(_ handler: @escaping @MainActor (UUID) -> Void) {
        tapHandler = handler
    }
}

private struct FixedTime: TimeSource {
    let date: Date
    func now() -> Date { date }
}

@MainActor
@Suite("AttentionNotifier", .timeLimit(.minutes(1)))
struct AttentionNotifierTests {
    private static let now = Date(timeIntervalSince1970: 5000)
    private let center = FakeCenter()
    private let defaults = makeDefaults()
    private let tab = UUID()

    private func makeNotifier(_ defaults: UserDefaults? = nil) -> AttentionNotifier {
        AttentionNotifier(center: center, defaults: defaults ?? self.defaults, timeSource: FixedTime(date: Self.now))
    }

    private func batch(_ kind: ActivityEvent.Kind = .turnFinished, at offset: TimeInterval = 1, startsOver: Bool = false) -> EventBatch {
        var batch = EventBatch(events: [ActivityEvent(timestamp: Self.now.addingTimeInterval(offset), kind: kind)], malformedLineCount: 0)
        batch.startsOver = startsOver
        return batch
    }

    private func enabledNotifier() async -> AttentionNotifier {
        center.status = .authorized
        let notifier = makeNotifier()
        await notifier.setEnabled(true)
        notifier.register(tab: tab, isInForeground: { false }, select: {})
        return notifier
    }

    private func settle() async {
        for _ in 0 ..< 5 { await Task.yield() }
    }

    @Test func `is off by default and never asks or posts`() async {
        let notifier = makeNotifier()
        notifier.register(tab: tab, isInForeground: { false }, select: {})
        notifier.handle(batch(), tab: tab)
        await settle()
        #expect(!notifier.isEnabled)
        #expect(center.requests == 0)
        #expect(center.posted.isEmpty)
    }

    @Test func `turning it on asks once and remembers the choice`() async {
        let notifier = makeNotifier()
        await notifier.setEnabled(true)
        #expect(notifier.isEnabled)
        #expect(notifier.authorization == .authorized)
        #expect(center.requests == 1)
        #expect(makeNotifier().isEnabled)
        await notifier.setEnabled(false)
        #expect(!makeNotifier().isEnabled)
    }

    @Test func `does not ask again when already decided`() async {
        center.status = .authorized
        await makeNotifier().setEnabled(true)
        #expect(center.requests == 0)
    }

    @Test func `posts a generic alert for the tab that needs attention`() async {
        let notifier = await enabledNotifier()
        notifier.handle(batch(.permissionRequested), tab: tab)
        await settle()
        #expect(center.posted == [AttentionAlert(reason: .permissionRequested, tab: tab)])
    }

    @Test func `denied permission is visible and nothing is posted`() async {
        center.grants = false
        let notifier = makeNotifier()
        notifier.register(tab: tab, isInForeground: { false }, select: {})
        await notifier.setEnabled(true)
        #expect(notifier.isBlocked)
        notifier.handle(batch(), tab: tab)
        await settle()
        #expect(center.posted.isEmpty)
        #expect(notifier.failure == AttentionNotifier.blockedMessage)
    }

    @Test func `a denied alert does not use up the rate limit`() async {
        center.status = .denied
        let notifier = makeNotifier()
        await notifier.setEnabled(true)
        notifier.register(tab: tab, isInForeground: { false }, select: {})
        notifier.handle(batch(), tab: tab)
        center.status = .authorized
        await notifier.refreshAuthorization()
        notifier.handle(batch(), tab: tab)
        await settle()
        #expect(center.posted.count == 1)
    }

    @Test func `a failed permission request is visible`() async {
        center.requestError = CocoaError(.fileWriteUnknown)
        let notifier = makeNotifier()
        await notifier.setEnabled(true)
        #expect(notifier.failure?.hasPrefix("Could not ask for notification permission.") == true)
    }

    @Test func `a failed post is visible and can be dismissed`() async {
        let notifier = await enabledNotifier()
        center.postError = CocoaError(.fileWriteUnknown)
        notifier.handle(batch(), tab: tab)
        await settle()
        #expect(notifier.failure?.hasPrefix("Could not show a notification.") == true)
        notifier.dismissFailure()
        #expect(notifier.failure == nil)
    }

    @Test func `replayed batches and old events never notify`() async {
        let notifier = await enabledNotifier()
        notifier.handle(batch(startsOver: true), tab: tab)
        notifier.handle(batch(at: -100), tab: tab)
        await settle()
        #expect(center.posted.isEmpty)
    }

    @Test func `no alert when the tab is in the foreground`() async {
        let notifier = await enabledNotifier()
        notifier.register(tab: tab, isInForeground: { true }, select: {})
        notifier.handle(batch(), tab: tab)
        await settle()
        #expect(center.posted.isEmpty)
    }

    @Test func `rate limits repeated alerts`() async {
        let notifier = await enabledNotifier()
        notifier.handle(batch(), tab: tab)
        notifier.handle(batch(), tab: tab)
        await settle()
        #expect(center.posted.count == 1)
    }

    @Test func `turning it off stops alerts`() async {
        let notifier = await enabledNotifier()
        await notifier.setEnabled(false)
        notifier.handle(batch(), tab: tab)
        await settle()
        #expect(center.posted.isEmpty)
    }

    @Test func `an unknown tab is ignored`() async {
        let notifier = await enabledNotifier()
        notifier.handle(batch(), tab: UUID())
        await settle()
        #expect(center.posted.isEmpty)
    }

    @Test func `a tap selects the tab`() async {
        let notifier = makeNotifier()
        var selected: [UUID] = []
        let other = UUID()
        notifier.register(tab: tab, isInForeground: { false }, select: { selected.append(tab) })
        notifier.register(tab: other, isInForeground: { false }, select: { selected.append(other) })
        center.tapHandler?(tab)
        center.tapHandler?(UUID())
        #expect(selected == [tab])
    }

    @Test func `observing a tab delivers its batches`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            let activity = TabActivity(
                id: tab,
                poller: EventFilePoller(url: url),
                captureModeFiles: CaptureModeFiles(),
                defaultCaptureMode: .full,
                shellEnvironment: [],
                interval: .milliseconds(10),
            )
            let notifier = await enabledNotifier()
            notifier.observe(activity, isInForeground: { false }, select: {})
            activity.start()
            let stamp = Self.now.addingTimeInterval(1).timeIntervalSince1970
            try appendRaw("{\"timestamp\":\(stamp),\"kind\":\"turn_finished\"}\n", to: url)
            for _ in 0 ..< 300 where center.posted.isEmpty {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(center.posted == [AttentionAlert(reason: .turnFinished, tab: tab)])
        }
    }
}

