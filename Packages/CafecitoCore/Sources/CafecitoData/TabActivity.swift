import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class TabActivity {
    public var captureModeOverride: CaptureMode? {
        didSet { retryCaptureMode() }
    }

    public private(set) var card = AgentCard.empty
    public private(set) var captureState = CaptureState.applied(.off)
    public private(set) var defaultCaptureMode: CaptureMode
    public private(set) var pythonIsAvailable = true
    public private(set) var failure: String?
    public private(set) var feed: ActivityFeed
    public nonisolated let id: UUID
    private let captureModeFiles: CaptureModeFiles
    private let pacer: PollPacer
    private var lock: TabLock?
    private var isStopped = false
    @ObservationIgnored var onRelease: (@MainActor @Sendable () -> Void)?
    @ObservationIgnored public var onBatch: (@MainActor (EventBatch) -> Void)?
    private var events: [ActivityEvent] = []
    private var lastEventAt: Date?
    private var claudeRunningSince: Date?
    private let poller: EventFilePoller
    private let recorder: URL?
    public nonisolated let shellEnvironment: [String]
    private var skippedLineCount = 0
    public private(set) var status = AgentStatus.noSession
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var processTask: Task<Void, Never>?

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
        recorder: URL? = nil,
        shellEnvironment: [String],
        pacer: PollPacer = PollPacer(),
    ) {
        self.captureModeFiles = captureModeFiles
        self.defaultCaptureMode = defaultCaptureMode
        self.failure = failure
        self.feed = feed
        self.id = id
        self.pacer = pacer
        self.lock = lock
        self.poller = poller
        self.recorder = recorder
        self.shellEnvironment = shellEnvironment
    }

    deinit {
        task?.cancel()
        processTask?.cancel()
        if let onRelease {
            Task { @MainActor in onRelease() }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        processTask?.cancel()
        processTask = nil
        onBatch = nil
        lock = nil
        isStopped = true
    }

    public func setVisible(_ isVisible: Bool) {
        pacer.setVisible(isVisible)
    }

    public func notePython(available: Bool) {
        pythonIsAvailable = available
    }

    public func health(at now: Date) -> CaptureHealth {
        CaptureHealth(
            CaptureHealth.Inputs(
                recorder: CaptureHealth.RecorderState(inspecting: recorder),
                eventFileIsWritable: EventFileAccess.isWritable(eventFile),
                captureMode: captureState.inEffect,
                lastEventAt: lastEventAt,
                claudeRunningSince: claudeRunningSince,
                skippedLineCount: skippedLineCount,
                now: now,
                pythonIsAvailable: pythonIsAvailable,
                hookWriteFailure: HookFailureFile().read(for: eventFile),
            ),
        )
    }

    public func watchClaude(processID: @escaping @MainActor () -> pid_t, every interval: Duration = .seconds(2)) {
        guard processTask == nil else { return }
        processTask = Task { [weak self] in
            while !Task.isCancelled {
                let running = await Self.isClaudeRunning(below: processID())
                guard let self else { return }
                noteClaude(running: running, at: .now)
                do {
                    try await Task.sleep(for: interval)
                } catch {
                    return
                }
            }
        }
    }

    func noteClaude(running: Bool, at date: Date) {
        if !running {
            claudeRunningSince = nil
        } else if claudeRunningSince == nil {
            claudeRunningSince = date
        }
    }

    @concurrent
    private static func isClaudeRunning(below processID: pid_t) async -> Bool {
        ProcessTree.hasDescendant(named: "claude", below: processID)
    }

    public func retryCaptureMode() {
        let wasRecording = captureState.isRecording
        applyCaptureMode()
        if !wasRecording, captureState.isRecording {
            status = .unknown
        }
    }

    func applyCaptureMode() {
        guard !isStopped else { return }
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
        let batches = poller.follow(pacer: pacer)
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
            events = []
            card = .empty
            skippedLineCount = 0
            lastEventAt = nil
        }
        if let latest = batch.events.map(\.timestamp).max() {
            lastEventAt = max(latest, lastEventAt ?? latest)
        }
        skippedLineCount += batch.malformedLineCount
        status = batch.events.reduce(status) { $0.applying($1) }
        feed.apply(contentsOf: batch.events)
        events += batch.events
        card = AgentCard.project(events)
        onBatch?(batch)
    }
}
