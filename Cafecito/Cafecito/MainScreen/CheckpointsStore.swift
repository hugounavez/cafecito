import CafecitoCore
import CafecitoData
import Foundation
import Observation

@MainActor
@Observable
final class CheckpointsStore {
    private(set) var list: CheckpointList?
    private(set) var loadFailure: CheckpointError?
    private(set) var createFailure: CheckpointError?
    private(set) var isLoading = false
    private(set) var isCreating = false
    private(set) var loadedFolder: URL?

    private let service: CheckpointService
    private var task: Task<Void, Never>?
    private var generation = 0

    init(queue: RepositoryWriteQueue) {
        service = CheckpointService(git: GitService(runner: ProcessGitRunner()), queue: queue)
    }

    func load(folder: URL?) {
        stop()
        guard let folder else {
            list = nil
            loadFailure = nil
            loadedFolder = nil
            return
        }
        if folder != loadedFolder {
            list = nil
            createFailure = nil
        }
        loadedFolder = folder
        loadFailure = nil
        isLoading = true
        let generation = generation
        task = Task { [weak self, service] in
            let result = await service.list(folder: folder)
            guard !Task.isCancelled, let self, self.generation == generation else { return }
            switch result {
            case .success(let loaded): list = loaded
            case .failure(let error):
                list = nil
                loadFailure = error
            }
            isLoading = false
            task = nil
        }
    }

    func create(label: String, folder: URL?) async -> Bool {
        guard let folder, !isCreating else { return false }
        isCreating = true
        createFailure = nil
        defer { isCreating = false }
        let result = await service.create(label: label, folder: folder)
        switch result {
        case .success:
            if loadedFolder == folder { load(folder: folder) }
            return true
        case .failure(let error):
            createFailure = error
            return false
        }
    }

    func clearCreateFailure() {
        createFailure = nil
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
        isLoading = false
    }
}
