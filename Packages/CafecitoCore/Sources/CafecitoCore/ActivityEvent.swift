import Foundation

public struct ActivityEvent: Sendable, Equatable, Codable {
    public enum Kind: Sendable, Equatable {
        case compactionStarted
        case notification
        case permissionRequested
        case promptSubmitted
        case sessionEnded
        case sessionStarted
        case toolFailed
        case toolFinished
        case toolStarted
        case turnFinished
        case unknown(String)
    }

    public struct Detail: Sendable, Equatable, Codable {
        package static let textLimit = 2000

        public let command: String?
        public let error: String?
        public let exitStatus: Int?
        public let paths: [String]?
        public let prompt: String?

        public init(command: String? = nil, error: String? = nil, exitStatus: Int? = nil, paths: [String]? = nil, prompt: String? = nil) {
            self.command = command
            self.error = error
            self.exitStatus = exitStatus
            self.paths = paths
            self.prompt = prompt
        }

        func merging(_ newer: Detail?) -> Detail {
            Detail(
                command: newer?.command ?? command,
                error: newer?.error ?? error,
                exitStatus: newer?.exitStatus ?? exitStatus,
                paths: newer?.paths ?? paths,
                prompt: newer?.prompt ?? prompt,
            )
        }

        private enum CodingKeys: String, CodingKey {
            case command
            case error
            case exitStatus = "exit_status"
            case paths
            case prompt
        }
    }

    public let timestamp: Date
    public let kind: Kind
    public let sessionID: String?
    public let toolName: String?
    public let toolUseID: String?
    public let detail: Detail?
    public let agentID: String?
    public let durationMS: Int?
    public let isInterrupt: Bool?
    public let notificationType: String?
    private let captureModeName: String?

    var recordedCaptureMode: CaptureMode? {
        captureModeName.flatMap(CaptureMode.init(rawValue:)) ?? (detail == nil ? nil : .full)
    }

    public init(
        timestamp: Date,
        kind: Kind,
        sessionID: String? = nil,
        toolName: String? = nil,
        toolUseID: String? = nil,
        detail: Detail? = nil,
        agentID: String? = nil,
        durationMS: Int? = nil,
        isInterrupt: Bool? = nil,
        notificationType: String? = nil,
        captureMode: CaptureMode? = nil,
    ) {
        self.timestamp = timestamp
        self.kind = kind
        self.sessionID = sessionID
        self.toolName = toolName
        self.toolUseID = toolUseID
        self.detail = detail
        self.agentID = agentID
        self.durationMS = durationMS
        self.isInterrupt = isInterrupt
        self.notificationType = notificationType
        captureModeName = captureMode?.rawValue
    }

    private enum CodingKeys: String, CodingKey {
        case timestamp
        case kind
        case sessionID = "session_id"
        case toolName = "tool_name"
        case toolUseID = "tool_use_id"
        case detail
        case agentID = "agent_id"
        case durationMS = "duration_ms"
        case isInterrupt = "is_interrupt"
        case notificationType = "notification_type"
        case captureModeName = "capture_mode"
    }
}

extension ActivityEvent.Kind: Codable {
    private static let known: [ActivityEvent.Kind] = [
        .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .sessionEnded,
        .sessionStarted, .toolFailed, .toolFinished, .toolStarted, .turnFinished,
    ]

    public init(name: String) {
        self = Self.known.first { $0.name == name } ?? .unknown(name)
    }

    public init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        self.init(name: name)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }

    private var name: String {
        switch self {
        case .compactionStarted: "compaction_started"
        case .notification: "notification"
        case .permissionRequested: "permission_requested"
        case .promptSubmitted: "prompt_submitted"
        case .sessionEnded: "session_ended"
        case .sessionStarted: "session_started"
        case .toolFailed: "tool_failed"
        case .toolFinished: "tool_finished"
        case .toolStarted: "tool_started"
        case .turnFinished: "turn_finished"
        case .unknown(let name): name
        }
    }
}
