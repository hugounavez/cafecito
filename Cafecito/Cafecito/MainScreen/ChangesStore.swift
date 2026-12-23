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
    private let writer: GitWriter
    private(set) var isWriting = false
    private(set) var writeFailure: GitWriteFailure?
    private var lastWrite: (request: GitWriteRequest, folder: URL)?
    private var pendingLoadFolder: URL??
    private var task: Task<Void, Never>?
    private var generation = 0
    private(set) var loadedFolder: URL?

    init(loader: ChangesLoader? = nil, writer: GitWriter? = nil) {
        let git = GitService(runner: ProcessGitRunner())
        self.loader = loader ?? ChangesLoader(git: git)
        self.writer = writer ?? GitWriter(git: git)
    }

    var isLoading: Bool { task != nil }

    func load(folder: URL?, reselect: ((ChangesModel) -> ChangeRowID?)? = nil) {
        if isWriting {
            pendingLoadFolder = .some(folder)
            return
        }
        if folder != loadedFolder || (lastWrite != nil && lastWrite?.folder != folder) {
            writeFailure = nil
            lastWrite = nil
        }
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
            if case .loaded(let model) = result {
                if let reselect {
                    selection = reselect(model)
                } else if let selection, model.row(for: selection) == nil {
                    self.selection = nil
                }
            } else {
                selection = nil
            }
            state = result
            revision += 1
            task = nil
        }
    }

    func perform(_ request: GitWriteRequest, folder: URL?) {
        guard let folder, !isWriting else { return }
        if request.target == .everything, case .loaded(let model) = state,
           model.sections.contains(where: { $0.section == .conflicts }) {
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
