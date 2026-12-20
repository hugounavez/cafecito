import Foundation

public struct ActivityEvent: Sendable, Equatable, Codable {
    public enum Kind: Sendable, Equatable {
        case sessionStarted
        case toolStarted
        case toolFailed
        case turnFinished
        case sessionEnded
        case unknown(String)
    }

    public struct Detail: Sendable, Equatable, Codable {
        public let command: String?
        public let exitStatus: Int?
        public let paths: [String]?
        public let prompt: String?

        public init(command: String? = nil, exitStatus: Int? = nil, paths: [String]? = nil, prompt: String? = nil) {
            self.command = command
            self.exitStatus = exitStatus
            self.paths = paths
            self.prompt = prompt
        }

        private enum CodingKeys: String, CodingKey {
            case command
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

    public init(
        timestamp: Date,
        kind: Kind,
        sessionID: String? = nil,
        toolName: String? = nil,
        toolUseID: String? = nil,
        detail: Detail? = nil,
    ) {
        self.timestamp = timestamp
        self.kind = kind
        self.sessionID = sessionID
        self.toolName = toolName
        self.toolUseID = toolUseID
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey {
        case timestamp
        case kind
        case sessionID = "session_id"
        case toolName = "tool_name"
        case toolUseID = "tool_use_id"
        case detail
    }
}

extension ActivityEvent.Kind: Codable {
    private static let names: [String: ActivityEvent.Kind] = [
        "session_started": .sessionStarted,
        "tool_started": .toolStarted,
        "tool_failed": .toolFailed,
        "turn_finished": .turnFinished,
        "session_ended": .sessionEnded,
    ]

    public init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        self = Self.names[name] ?? .unknown(name)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .unknown(let name):
            try container.encode(name)
        default:
            let name = Self.names.first { $0.value == self }?.key ?? ""
            try container.encode(name)
        }
    }
}
