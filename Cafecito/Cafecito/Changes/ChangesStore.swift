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
    private(set) var requestOutcome: ChangesSelectionRequest.Outcome?
    private var pendingRequest = PendingChangesRequest()

    private let loader: ChangesLoader
    private let writer: GitWriter
    private let discarder: GitDiscarder
    let writeQueue: RepositoryWriteQueue
    private(set) var isWriting = false
    private(set) var isPreparingDiscard = false
    var isBusy: Bool { isWriting || isPreparingDiscard }
    private(set) var writeFailure: GitWriteFailure?
    private var lastWrite: (request: GitWriteRequest, folder: URL)?
    private var pendingLoadFolder: URL??
    private var task: Task<Void, Never>?
    private var generation = 0
    private(set) var loadedFolder: URL?

    init(
        loader: ChangesLoader? = nil,
        writer: GitWriter? = nil,
        discarder: GitDiscarder? = nil,
        queue: RepositoryWriteQueue = RepositoryWriteQueue(),
    ) {
        let git = GitService(runner: ProcessGitRunner())
        writeQueue = queue
        self.loader = loader ?? ChangesLoader(git: git)
        self.writer = writer ?? GitWriter(git: git, queue: queue)
        self.discarder = discarder ?? GitDiscarder(git: git, queue: queue)
    }

    var isLoading: Bool { task != nil }

    /// The list may still be loading: the request waits and is applied once, to the load of the same folder.
    func open(_ request: ChangesSelectionRequest, folder: URL) {
        requestOutcome = nil
        pendingRequest.submit(request, folder: folder)
        load(folder: folder)
    }

    func screenClosed() {
        pendingRequest.cancel()
    }

    func userSelected(_ id: ChangeRowID?) {
        selection = id
        pendingRequest.cancel()
        requestOutcome = nil
    }

    func load(folder: URL?, reselect: ((ChangesModel) -> ChangeRowID?)? = nil) {
        pendingRequest.folderChanged(to: folder)
        if isWriting {
            pendingLoadFolder = .some(folder)
            return
        }
        if folder != loadedFolder || (lastWrite != nil && lastWrite?.folder != folder) {
            writeFailure = nil
            lastWrite = nil
        }
        stop()
        if folder != loadedFolder { requestOutcome = nil }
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
        let generation = generation
        task = Task { [weak self, loader] in
            let loaded = await loader.load(folder: folder)
            guard !Task.isCancelled, let self, self.generation == generation else { return }
            let result = loaded ?? .gitFailed(message: "Loading the changes was interrupted. Try again.")
            if case let .loaded(model) = result {
                if let reselect {
                    selection = reselect(model)
                } else if let selection, model.row(for: selection) == nil {
                    self.selection = nil
                }
            } else {
                selection = nil
                requestOutcome = nil
            }
            if case let .loaded(model) = result {
                requestOutcome = nil
                if let outcome = pendingRequest.consume(for: folder, model: model) {
                    switch outcome {
                    case let .select(id):
                        selection = id
                    case .noChange:
                        selection = nil
                        requestOutcome = outcome
                    }
                }
            }
            state = result
            revision += 1
            task = nil
        }
    }

    func perform(_ request: GitWriteRequest, folder: URL?) {
        guard let folder, !isBusy else { return }
        if request.target == .everything, case let .loaded(model) = state,
           model.sections.contains(where: { $0.section == .conflicts })
        {
            writeFailure = .conflictsPresent
            lastWrite = nil
            return
        }
        isWriting = true
        writeFailure = nil
        lastWrite = (request, folder)
        stop()
        Task { [self, writer] in
            let result = await writer.perform(request, folder: folder)
            writeFailure = result.failure
            isWriting = false
            let target = pendingLoadFolder ?? folder
            pendingLoadFolder = nil
            load(folder: target, reselect: target == folder ? { model in
                GitWriteControls.selection(after: request, previous: self.selection, in: model)
            } : nil)
        }
    }

    func prepareDiscard(_ plan: DiscardPlan, folder: URL?) async -> DiscardPlan? {
        guard let folder, !isBusy, !isLoading, loadedFolder == folder else { return nil }
        isPreparingDiscard = true
        defer { isPreparingDiscard = false }
        let currentGeneration = generation
        let result = await discarder.prepare(plan, folder: folder)
        guard generation == currentGeneration, loadedFolder == folder else { return nil }
        switch result {
        case let .success(prepared): return prepared
        case let .failure(refusal):
            reportDiscardRefusal(refusal)
            return nil
        }
    }

    func discard(_ plan: DiscardPlan, folder: URL?) {
        guard let folder, !isBusy else { return }
        isWriting = true
        writeFailure = nil
        lastWrite = nil
        stop()
        Task { [self, discarder] in
            let outcome = await discarder.perform(plan, folder: folder)
            writeFailure = outcome.report.map { .report($0) }
            isWriting = false
            let target = pendingLoadFolder ?? folder
            pendingLoadFolder = nil
            load(folder: target)
        }
    }

    func reportDiscardRefusal(_ refusal: DiscardRefusal) {
        writeFailure = .report("Nothing was discarded. " + refusal.message)
        lastWrite = nil
    }

    var canRetryWrite: Bool { lastWrite != nil }

    func retryWrite() {
        guard let lastWrite else { return }
        perform(lastWrite.request, folder: lastWrite.folder)
    }

    func dismissWriteFailure() {
        writeFailure = nil
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
    }
}
