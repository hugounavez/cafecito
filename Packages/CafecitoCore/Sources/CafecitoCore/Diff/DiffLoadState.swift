public enum DiffLoadState: Equatable, Sendable {
    case none, loading
    case loaded(DiffViewModel)
    case notShown(String)
    case failed(String)
}
