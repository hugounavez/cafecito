public enum ConflictContent: Equatable, Sendable {
    case absent
    case text(String, ConflictTextFlags)
    case binary(size: Int)
    case tooLarge(size: Int)
    case symlink(target: String)
    case submodule(objectID: String)
    case unreadable(String)
}
