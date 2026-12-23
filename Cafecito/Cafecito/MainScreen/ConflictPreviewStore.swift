import CafecitoCore
import CafecitoData
import Foundation
import Observation

@MainActor
@Observable
final class ConflictPreviewStore {
    private(set) var state: ConflictPreviewState = .none
    private(set) var needsListRefresh = false

    private let loader: ConflictPreviewLoader
    private var task: Task<Void, Never>?
    private var generation = 0
    private var previousID: ChangeRowID?
    private var previousFolder: URL?
    private var refreshedFor: ChangeRowID?

    init(loader: ConflictPreviewLoader = ConflictPreviewLoader(git: GitService(runner: ProcessGitRunner()))) {
        self.loader = loader
    }

    func load(row: ChangeRow?, folder: URL?) {
        stop()
        guard let row, let folder else {
            state = .none
            previousID = nil
            previousFolder = nil
            refreshedFor = nil
            return
        }
        if folder != previousFolder { refreshedFor = nil }
        if case .failed = state {
            state = .loading
        } else if row.id != previousID || folder != previousFolder {
            state = .loading
        }
        previousID = row.id
        previousFolder = folder
        let generation = self.generation
        task = Task { [weak self, loader] in
            let loaded = await loader.load(row: row, folder: folder)
            guard !Task.isCancelled, let self, self.generation == generation else { return }
            let result = loaded ?? .failed("Loading the conflict was interrupted. Try again.")
            state = result
            if case .notConflicted = result {
                // Refresh the list once per row so an inconsistent status cannot cause a reload loop.
                if refreshedFor != row.id {
                    refreshedFor = row.id
                    needsListRefresh = true
                }
            } else {
                refreshedFor = nil
            }
            task = nil
        }
    }

    func state(for id: ChangeRowID?, folder: URL?) -> ConflictPreviewState {
        guard let id, let folder else { return .none }
        return id == previousID && folder == previousFolder ? state : .loading
    }

    func consumeListRefresh() -> Bool {
        defer { needsListRefresh = false }
        return needsListRefresh
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
    }
}
