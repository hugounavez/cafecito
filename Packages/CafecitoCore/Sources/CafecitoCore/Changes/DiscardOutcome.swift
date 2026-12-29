public struct DiscardOutcome: Equatable, Sendable {
    public let discarded: [String]
    public let notDiscarded: [String]
    public let failure: GitWriteFailure?
    public let refusal: DiscardRefusal?

    public init(discarded: [String], notDiscarded: [String], failure: GitWriteFailure? = nil, refusal: DiscardRefusal? = nil) {
        self.discarded = discarded
        self.notDiscarded = notDiscarded
        self.failure = failure
        self.refusal = refusal
    }

    public var report: String? {
        if let refusal { return "Nothing was discarded. " + refusal.message }
        guard failure != nil || !notDiscarded.isEmpty else { return nil }
        func list(_ paths: [String]) -> String {
            paths.prefix(5).joined(separator: ", ") + (paths.count > 5 ? " and \(paths.count - 5) more" : "")
        }
        var lines = [discarded.isEmpty ? "Nothing was confirmed discarded." : "Discarded: " + list(discarded)]
        if !notDiscarded.isEmpty {
            lines.append("Not discarded or not confirmed: " + list(notDiscarded))
        }
        if let failure { lines.append(failure.message) }
        return lines.joined(separator: "\n")
    }
}
