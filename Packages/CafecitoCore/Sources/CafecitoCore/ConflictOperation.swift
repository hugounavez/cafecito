public enum ConflictOperation: Equatable, Sendable {
    case merge(incoming: String?)
    case rebase(onto: String, branch: String?)
    case cherryPick(commit: String)
    case revert(commit: String)
    case stash
    case unknown
}
