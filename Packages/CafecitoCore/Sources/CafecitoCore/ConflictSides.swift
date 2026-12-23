public struct ConflictSides: Equatable, Sendable {
    public let ours: String
    public let theirs: String
    public let swapped: Bool
    public let operation: ConflictOperation
    public let head: String?

    public init(ours: String, theirs: String, swapped: Bool, operation: ConflictOperation, head: String? = nil) {
        self.ours = ours
        self.theirs = theirs
        self.swapped = swapped
        self.operation = operation
        self.head = head
    }

    public static func make(operation: ConflictOperation, head: String) -> Self {
        let current = "\(head) (current)"
        let labels: (String, String, Bool)
        switch operation {
        case .merge(let incoming):
            labels = (current, incoming.map { "\($0) (incoming)" } ?? "Incoming changes", false)
        case .rebase(let onto, let branch):
            labels = ("\(onto) (upstream)", branch.map { "\($0) (your commit)" } ?? "Your commit", true)
        case .cherryPick(let commit):
            labels = (current, "Cherry-picked \(commit)", false)
        case .revert(let commit):
            labels = (current, "Reverting \(commit)", false)
        case .stash:
            labels = ("Current changes", "Stashed changes", false)
        case .unknown:
            labels = ("Ours", "Theirs", false)
        }
        return Self(ours: labels.0, theirs: labels.1, swapped: labels.2, operation: operation, head: head)
    }
}
