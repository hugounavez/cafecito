public enum PaneFocus: Sendable, Equatable {
    case terminal
    case feed

    public static func next(terminalIsFocused: Bool) -> PaneFocus {
        terminalIsFocused ? .feed : .terminal
    }
}
