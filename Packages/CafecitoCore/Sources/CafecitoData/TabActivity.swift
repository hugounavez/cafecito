import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class TabActivity {
    public var captureModeOverride: CaptureMode? {
        didSet { retryCaptureMode() }
    }

    public private(set) var captureState = CaptureState.applied(.off)
    public private(set) var defaultCaptureMode: CaptureMode
    public private(set) var failure: String?
    public private(set) var feed: ActivityFeed
    public nonisolated let id: UUID
    private let captureModeFiles: CaptureModeFiles
    private let interval: Duration
    private let lock: TabLock?
    @ObservationIgnored var onRelease: (@MainActor @Sendable () -> Void)?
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
        captureModeFiles: CaptureModeFiles,
        defaultCaptureMode: CaptureMode,
        failure: String? = nil,
        feed: ActivityFeed = ActivityFeed(),
        lock: TabLock? = nil,
        shellEnvironment: [String],
        interval: Duration = .milliseconds(200),
    ) {
        self.captureModeFiles = captureModeFiles
        self.defaultCaptureMode = defaultCaptureMode
        self.failure = failure
        self.feed = feed
        self.id = id
        self.interval = interval
        self.lock = lock
        self.poller = poller
        self.shellEnvironment = shellEnvironment
    }

    deinit {
        task?.cancel()
        if let onRelease {
            Task { @MainActor in onRelease() }
        }
    }

    public func retryCaptureMode() {
        let wasRecording = captureState.isRecording
        applyCaptureMode()
        if !wasRecording, captureState.isRecording {
            status = .unknown
        }
    }

    func applyCaptureMode() {
        let mode = captureModeOverride ?? defaultCaptureMode
        do {
            try captureModeFiles.write(mode, for: eventFile)
            captureState = .applied(mode)
        } catch {
            captureState = .failed(
                requested: mode,
                inEffect: try? captureModeFiles.read(for: eventFile),
                reason: error.localizedDescription,
            )
        }
    }

    func setDefaultCaptureMode(_ mode: CaptureMode) {
        defaultCaptureMode = mode
        guard captureModeOverride == nil else { return }
        retryCaptureMode()
    }

    func start() {
        guard task == nil else { return }
        let batches = poller.follow(every: interval)
        task = Task { [weak self] in
            do {
                for try await batch in batches {
                    guard let self else { return }
                    apply(batch)
                }
            } catch {
                self?.failure = "Activity stopped: \(error.localizedDescription)"
            }
        }
    }

    private func apply(_ batch: EventBatch) {
        if batch.startsOver {
            feed.reset()
            skippedLineCount = 0
        }
        skippedLineCount += batch.malformedLineCount
        status = batch.events.reduce(status) { $0.applying($1) }
        feed.apply(contentsOf: batch.events)
    }
}
