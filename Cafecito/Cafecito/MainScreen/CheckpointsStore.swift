import CafecitoCore
import CafecitoData
import Foundation
import Observation

struct PendingRollback: Equatable {
    let plan: RollbackPlan
    let checkpoint: Checkpoint
    let folder: URL
}

enum RollbackReport: Equatable {
    case success(String)
    case failure(String)

    var isFailure: Bool {
        if case .failure = self { true } else { false }
    }

    var text: String {
        switch self {
        case .success(let text), .failure(let text): text
        }
    }
}

@MainActor
@Observable
final class CheckpointsStore {
    private(set) var list: CheckpointList?
    private(set) var loadFailure: CheckpointError?
    private(set) var createFailure: CheckpointError?
    private(set) var isLoading = false
    private(set) var isCreating = false
    private(set) var loadedFolder: URL?
    private(set) var isRollingBack = false
    private(set) var pendingRollback: PendingRollback?
    private(set) var rollbackReport: RollbackReport?

    private let service: CheckpointService
    private let rollbackService: RollbackService
    private var task: Task<Void, Never>?
    private var generation = 0
    private var rollbackEpoch = 0

    init(queue: RepositoryWriteQueue) {
        let git = GitService(runner: ProcessGitRunner())
        service = CheckpointService(git: git, queue: queue)
        rollbackService = RollbackService(git: git, queue: queue)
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

    func beginRollback(_ checkpoint: Checkpoint, folder: URL?) async {
        guard let folder, !isRollingBack else { return }
        isRollingBack = true
        rollbackReport = nil
        let epoch = rollbackEpoch
        defer { isRollingBack = false }
        let result = await rollbackService.assess(checkpoint, folder: folder)
        guard epoch == rollbackEpoch else { return }
        switch result {
        case .success(let plan): pendingRollback = PendingRollback(plan: plan, checkpoint: checkpoint, folder: folder)
        case .failure(let error): rollbackReport = .failure(error.message)
        }
    }

    func takePendingRollback() -> PendingRollback? {
        defer { pendingRollback = nil }
        return isRollingBack ? nil : pendingRollback
    }

    func confirmRollback(_ pending: PendingRollback) async {
        guard !isRollingBack else { return }
        isRollingBack = true
        defer { isRollingBack = false }
        let name = pending.folder.lastPathComponent
        switch await rollbackService.rollBack(to: pending.plan, checkpoint: pending.checkpoint, folder: pending.folder) {
        case .success(let plan): rollbackReport = .success("\(name): " + RollbackConfirmation.success(plan))
        case .failure(let error): rollbackReport = .failure("\(name): " + error.message)
        }
        if loadedFolder == pending.folder { load(folder: pending.folder) }
    }

    func folderChanged() {
        rollbackEpoch += 1
        pendingRollback = nil
        rollbackReport = nil
    }

    func cancelRollback() {
        pendingRollback = nil
    }

    func dismissRollbackReport() {
        rollbackReport = nil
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
