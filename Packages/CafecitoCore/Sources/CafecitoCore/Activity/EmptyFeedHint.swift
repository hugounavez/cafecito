public enum EmptyFeedHint {
    public static func detail(isWrapped: Bool) -> String {
        if isWrapped {
            "Run claude in the terminal and activity is recorded automatically, or press Cmd+E to run it for you."
        } else {
            "Run claude with Cmd+E to record its activity. Typing claude in this tab is not recorded, because the wrapper is off or unavailable."
        }
    }
}
