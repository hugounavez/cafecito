import Foundation

public enum FleetScreenState: Equatable, Sendable {
    case noFolder
    case loading
    case notARepository
    case gitFailed(message: String)
    case loaded(entries: [FleetEntry], hiddenCount: Int)

    public var entries: [FleetEntry] {
        if case let .loaded(entries, _) = self { entries } else { [] }
    }

    /// `.listed` keeps the details of worktrees that were already shown until their fresh entry arrives.
    public func applying(_ update: FleetUpdate) -> FleetScreenState {
        switch update {
        case let .listed(listed, hiddenCount):
            let previous = Dictionary(entries.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
            let merged = listed.map { entry -> FleetEntry in
                guard entry.state == .loading, var old = previous[entry.path], old.state != .loading else { return entry }
                old.displayName = entry.displayName
                old.isMain = entry.isMain
                old.isCurrent = entry.isCurrent
                old.tabs = entry.tabs
                return old
            }
            return .loaded(entries: merged, hiddenCount: hiddenCount)
        case let .entry(entry):
            guard case let .loaded(entries, hiddenCount) = self, let index = entries.firstIndex(where: { $0.path == entry.path }) else {
                return self
            }
            var updated = entries
            updated[index] = entry
            return .loaded(entries: updated, hiddenCount: hiddenCount)
        case let .listFailed(message):
            return message.hasSuffix(GitError.notARepository(folder: "").message) ? .notARepository : .gitFailed(message: message)
        }
    }

    /// Marks one worktree as loading again (per-card Retry).
    public func reloading(path: String) -> FleetScreenState {
        guard case let .loaded(entries, hiddenCount) = self else { return self }
        var updated = entries
        guard let index = updated.firstIndex(where: { $0.path == path }) else { return self }
        updated[index].state = .loading
        return .loaded(entries: updated, hiddenCount: hiddenCount)
    }

    /// A load for another folder shows the old results only while the folder is still inside one of their worktrees.
    public func keptForLoad(of folder: String, resolve: (String) -> String = WorktreeStartFolder.canonical) -> FleetScreenState {
        guard case let .loaded(entries, _) = self,
              WorktreeStartFolder.containing(folder: folder, worktreePaths: entries.map(\.path), resolve: resolve) != nil
        else { return .loading }
        return self
    }
}
