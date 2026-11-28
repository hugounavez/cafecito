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

    public let timestamp: Date
    public let kind: Kind

    public init(timestamp: Date, kind: Kind) {
        self.timestamp = timestamp
        self.kind = kind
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
