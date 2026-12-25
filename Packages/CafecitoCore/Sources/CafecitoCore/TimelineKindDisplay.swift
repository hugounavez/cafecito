public enum TimelineColorToken: Sendable, Equatable {
    case gray, blue, purple, teal, orange, green, red
}

extension TimelineKind {
    public var label: String {
        switch self {
        case .other: "Other"
        case .tool: "Tool"
        case .subagent: "Subagent"
        case .prompt: "Prompt"
        case .stop: "Turn finished"
        case .attention: "Needs attention"
        case .toolFailed: "Tool failed"
        }
    }

    public var symbolName: String {
        switch self {
        case .other: "circle"
        case .tool: "wrench.and.screwdriver"
        case .subagent: "person.2"
        case .prompt: "text.bubble"
        case .stop: "checkmark.circle"
        case .attention: "hand.raised"
        case .toolFailed: "xmark.octagon"
        }
    }

    public var colorToken: TimelineColorToken {
        switch self {
        case .other: .gray
        case .tool: .blue
        case .subagent: .purple
        case .prompt: .teal
        case .stop: .green
        case .attention: .orange
        case .toolFailed: .red
        }
    }
}
