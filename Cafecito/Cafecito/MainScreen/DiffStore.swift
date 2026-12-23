import CafecitoCore
import CafecitoData
import Foundation
import Observation

@MainActor
@Observable
final class DiffStore {
    private(set) var state: DiffLoadState = .none

    private let loader: DiffLoader
    private var task: Task<Void, Never>?
    private var generation = 0
    private var previousID: ChangeRowID?
    private var previousFolder: URL?

    init(loader: DiffLoader = DiffLoader(git: GitService(runner: ProcessGitRunner()))) {
        self.loader = loader
    }

    func load(row: ChangeRow?, folder: URL?) {
        stop()
        guard let row, let folder else {
            state = .none
            previousID = nil
            previousFolder = nil
            return
        }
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
            state = loaded ?? .failed("Loading the diff was interrupted. Try again.")
            task = nil
        }
    }

    func state(for id: ChangeRowID?, folder: URL?) -> DiffLoadState {
        guard let id, let folder else { return .none }
        return id == previousID && folder == previousFolder ? state : .loading
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
    }
}
