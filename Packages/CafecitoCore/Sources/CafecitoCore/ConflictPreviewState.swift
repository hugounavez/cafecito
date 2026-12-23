public enum ConflictPreviewState: Equatable, Sendable {
    case none, loading
    case loaded(ConflictPreviewModel)
    case notConflicted(String)
    case failed(String)
}
