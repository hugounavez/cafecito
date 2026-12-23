import Foundation

public struct CaptureHealth: Sendable, Equatable {
    public enum RecorderState: Sendable, Equatable {
        case ready
        case missing
        case notExecutable
    }

    public struct Inputs: Sendable, Equatable {
        public var recorder: RecorderState
        public var eventFileIsWritable: Bool
        public var captureMode: CaptureMode?
        public var lastEventAt: Date?
        public var claudeRunningSince: Date?
        public var skippedLineCount: Int
        public var now: Date

        public init(
            recorder: RecorderState,
            eventFileIsWritable: Bool,
            captureMode: CaptureMode?,
            lastEventAt: Date?,
            claudeRunningSince: Date?,
            skippedLineCount: Int,
            now: Date,
        ) {
            self.recorder = recorder
            self.eventFileIsWritable = eventFileIsWritable
            self.captureMode = captureMode
            self.lastEventAt = lastEventAt
            self.claudeRunningSince = claudeRunningSince
            self.skippedLineCount = skippedLineCount
            self.now = now
        }
    }

    public enum Severity: Sendable, Equatable {
        case problem
        case warning
        case note
    }

    public enum Reason: Sendable, Equatable, Identifiable {
        case recorderMissing
        case recorderNotExecutable
        case eventFileNotWritable
        case captureModeUnknown
        case captureOff
        case noEventSinceClaudeStarted(TimeInterval)
        case unreadableLines(Int)

        public var id: String {
            switch self {
            case .recorderMissing: "recorderMissing"
            case .recorderNotExecutable: "recorderNotExecutable"
            case .eventFileNotWritable: "eventFileNotWritable"
            case .captureModeUnknown: "captureModeUnknown"
            case .captureOff: "captureOff"
            case .noEventSinceClaudeStarted: "noEventSinceClaudeStarted"
            case .unreadableLines: "unreadableLines"
            }
        }

        public var severity: Severity {
            switch self {
            case .recorderMissing, .recorderNotExecutable, .eventFileNotWritable, .captureModeUnknown: .problem
            case .noEventSinceClaudeStarted, .unreadableLines: .warning
            case .captureOff: .note
            }
        }

        public var message: String {
            switch self {
            case .recorderMissing:
                "The recorder program is missing from the app, so hooks cannot write events."
            case .recorderNotExecutable:
                "The recorder program is in the app but cannot be run, so hooks cannot write events."
            case .eventFileNotWritable:
                "The event file of this tab cannot be written, so events cannot be recorded."
            case .captureModeUnknown:
                "The capture mode of this tab could not be set, so the recorder may record nothing."
            case .captureOff:
                "Capture is off for this tab, so no events are recorded."
            case let .noEventSinceClaudeStarted(seconds):
                "A claude process has run in this tab for \(Self.duration(seconds)) and no event has arrived. Claude may not have been started with the Cafecito plugin, or something may be stopping its hooks from running. Cafecito cannot tell which."
            case let .unreadableLines(count):
                count == 1 ? "1 unreadable activity line skipped" : "\(count) unreadable activity lines skipped"
            }
        }

        private static func duration(_ seconds: TimeInterval) -> String {
            let whole = Int(seconds.rounded(.down))
            if whole < 60 { return "\(whole) s" }
            if whole < 3600 { return "\(whole / 60) min" }
            return "\(whole / 3600) h"
        }
    }

    public static let defaultGrace: TimeInterval = 15

    public let reasons: [Reason]

    public var visibleReasons: [Reason] {
        reasons.filter { $0.severity != .note }
    }

    public var isHealthy: Bool {
        visibleReasons.isEmpty
    }

    public init(_ inputs: Inputs, grace: TimeInterval = Self.defaultGrace) {
        var reasons: [Reason] = []
        switch inputs.recorder {
        case .ready: break
        case .missing: reasons.append(.recorderMissing)
        case .notExecutable: reasons.append(.recorderNotExecutable)
        }
        if !inputs.eventFileIsWritable {
            reasons.append(.eventFileNotWritable)
        }
        switch inputs.captureMode {
        case nil: reasons.append(.captureModeUnknown)
        case .off: reasons.append(.captureOff)
        case .full, .metadataOnly: break
        }
        if let missing = Self.silence(inputs, grace: grace) {
            reasons.append(.noEventSinceClaudeStarted(missing))
        }
        if inputs.skippedLineCount > 0 {
            reasons.append(.unreadableLines(inputs.skippedLineCount))
        }
        self.reasons = reasons
    }

    private static func silence(_ inputs: Inputs, grace: TimeInterval) -> TimeInterval? {
        guard let since = inputs.claudeRunningSince else { return nil }
        guard inputs.captureMode != nil, inputs.captureMode != .off else { return nil }
        let elapsed = inputs.now.timeIntervalSince(since)
        guard elapsed >= grace else { return nil }
        if let last = inputs.lastEventAt, last >= since { return nil }
        return elapsed
    }
}
