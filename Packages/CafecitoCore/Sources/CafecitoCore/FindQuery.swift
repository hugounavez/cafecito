public enum FindQuery: Sendable {
    public static func normalized(_ text: String) -> String? {
        text.isEmpty ? nil : text
    }
}

public enum FindStatus: Sendable {
    public static let matchLimit = 1000

    public static func text(query: String, index: Int, total: Int) -> String {
        guard FindQuery.normalized(query) != nil else { return "" }
        guard total > 0 else { return "No matches" }

        let count = total >= matchLimit ? "\(matchLimit)+" : "\(total)"
        if index == 0 {
            return total == 1 ? "1 match" : "\(count) matches"
        }
        return "\(index) of \(count)"
    }
}

public enum FindShortcutAction: Sendable, Equatable {
    case showBar
    case step

    public static func forStep(hasQuery: Bool) -> FindShortcutAction {
        hasQuery ? .step : .showBar
    }
}
