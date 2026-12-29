public enum ChangesLoadState: Equatable, Sendable {
    case noFolder, loading
    case loaded(ChangesModel)
    case notARepository(folder: String)
    case gitFailed(message: String)

    public var isLoaded: Bool {
        if case .loaded = self { true } else { false }
    }

    public var message: String? {
        switch self {
        case .notARepository: "This folder is not inside a Git repository."
        case .gitFailed(let message): message
        default: nil
        }
    }
}
