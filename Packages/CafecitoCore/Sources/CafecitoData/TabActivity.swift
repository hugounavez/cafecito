import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class TabActivity {
    public private(set) var failure: String?
    public nonisolated let id: UUID
    private let interval: Duration
    private let poller: EventFilePoller
    public nonisolated let shellEnvironment: [String]
    private var skippedLineCount = 0
    public private(set) var status = AgentStatus.noSession
    @ObservationIgnored private var task: Task<Void, Never>?

    public var eventFile: URL {
        poller.url
    }

    public var skippedLinesWarning: String? {
        switch skippedLineCount {
        case 0: nil
        case 1: "1 unreadable activity line skipped"
        default: "\(skippedLineCount) unreadable activity lines skipped"
        }
    }

    init(
        id: UUID,
        poller: EventFilePoller,
        failure: String? = nil,
        shellEnvironment: [String],
        interval: Duration = .milliseconds(200),
    ) {
        self.failure = failure
        self.id = id
        self.interval = interval
        self.poller = poller
        self.shellEnvironment = shellEnvironment
    }

    deinit {
        task?.cancel()
    }

    func start() {
        guard task == nil else { return }
        let events = poller.follow(every: interval) { [weak self] count in
            Task { @MainActor in
                self?.skippedLineCount += count
            }
        }
        task = Task { [weak self] in
            do {
                for try await event in events {
                    guard let self else { return }
                    status = status.applying(event)
                }
            } catch {
                self?.failure = "Activity stopped: \(error.localizedDescription)"
            }
        }
    }
}
