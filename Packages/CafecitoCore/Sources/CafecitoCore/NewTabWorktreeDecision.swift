public enum NewTabWorktreeDecision: Equatable, Sendable {
    case openNow
    case ask([Worktree])
    case openWithNotice(String)

    public static func decide(_ result: Result<[Worktree], GitError>) -> Self {
        switch result {
        case let .success(worktrees):
            worktrees.count > 1 ? .ask(worktrees) : .openNow
        case .failure(.notARepository):
            .openNow
        case let .failure(error):
            .openWithNotice("Could not list Git worktrees: \(error.message)")
        }
    }
}

public extension Worktree {
    var displayTitle: String {
        switch head {
        case let .branch(name): name
        case .detached: "Detached HEAD"
        case .bare: "Bare"
        }
    }

    var unavailableReason: String? {
        if head == .bare {
            return "Bare repository, no working folder"
        }
        if isPrunable {
            return pruneReason.map { "Missing folder (prunable): \($0)" } ?? "Missing folder (prunable)"
        }
        if isLocked {
            return lockReason.map { "Locked: \($0)" } ?? "Locked"
        }
        return nil
    }
}
