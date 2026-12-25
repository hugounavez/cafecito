public enum ConflictKind: Equatable, Sendable {
    case bothModified, bothAdded, bothDeleted, addedByUs, addedByThem, deletedByUs, deletedByThem

    public init?(index: StatusCode, worktree: StatusCode) {
        switch (index, worktree) {
        case (.unmerged, .unmerged): self = .bothModified
        case (.added, .added): self = .bothAdded
        case (.deleted, .deleted): self = .bothDeleted
        case (.added, .unmerged): self = .addedByUs
        case (.unmerged, .added): self = .addedByThem
        case (.deleted, .unmerged): self = .deletedByUs
        case (.unmerged, .deleted): self = .deletedByThem
        default: return nil
        }
    }

    public init?(entry: StatusEntry) {
        self.init(index: entry.index, worktree: entry.worktree)
    }
}
