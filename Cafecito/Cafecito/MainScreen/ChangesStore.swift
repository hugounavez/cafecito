import CafecitoCore
import CafecitoData
import Foundation
import Observation

@MainActor
@Observable
final class ChangesStore {
    private(set) var state: ChangesLoadState = .noFolder
    private(set) var revision = 0
    var selection: ChangeRowID?

    private let loader: ChangesLoader
    private var task: Task<Void, Never>?
    private var generation = 0
    private(set) var loadedFolder: URL?

    init(loader: ChangesLoader = ChangesLoader(git: GitService(runner: ProcessGitRunner()))) {
        self.loader = loader
    }

    var isLoading: Bool { task != nil }

    func load(folder: URL?) {
        stop()
        guard let folder else {
            state = .noFolder
            selection = nil
            loadedFolder = nil
            return
        }
        let sameFolder = folder == loadedFolder
        if !sameFolder { selection = nil }
        if !sameFolder || !state.isLoaded { state = .loading }
        loadedFolder = folder
        let generation = self.generation
        task = Task { [weak self, loader] in
            let loaded = await loader.load(folder: folder)
            guard !Task.isCancelled, let self, self.generation == generation else { return }
            let result = loaded ?? .gitFailed(message: "Loading the changes was interrupted. Try again.")
            if case .loaded(let model) = result,
               let selection, model.row(for: selection) != nil {
                self.selection = selection
            } else {
                selection = nil
            }
            state = result
            revision += 1
            task = nil
        }
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
    }
}
