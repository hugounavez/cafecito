import CafecitoCore
import CafecitoData
import Foundation
import Observation

@MainActor
@Observable
final class FleetStore {
    private(set) var state: FleetScreenState = .noFolder
    private(set) var isRefreshing = false

    private let loader: FleetLoader
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var retryTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var lastFolder: URL?

    init(loader: FleetLoader = FleetLoader(runner: ProcessGitRunner())) {
        self.loader = loader
    }

    /// Starts a fresh load and cancels any earlier one. Earlier results stay visible while it runs.
    func load(folder: URL?, tabs: [FleetTab]) {
        stop()
        guard let folder else {
            state = .noFolder
            lastFolder = nil
            return
        }
        lastFolder = folder
        state = state.keptForLoad(of: folder.path)
        isRefreshing = true
        let generation = generation
        let stream = loader.updates(folder: folder, tabs: tabs, currentFolder: folder.path)
        task = Task { [weak self] in
            for await update in stream {
                guard let self, self.generation == generation else { return }
                state = state.applying(update)
            }
            guard let self, self.generation == generation else { return }
            isRefreshing = false
            task = nil
        }
    }

    func refresh(tabs: [FleetTab]) {
        guard let lastFolder else { return }
        load(folder: lastFolder, tabs: tabs)
    }

    /// While a refresh is running the failed worktree is read again by that refresh.
    func retry(path: String, tabs: [FleetTab]) {
        guard task == nil else {
            refresh(tabs: tabs)
            return
        }
        guard let entry = state.entries.first(where: { $0.path == path }), retryTasks[path] == nil else { return }
        state = state.reloading(path: path)
        let generation = generation
        retryTasks[path] = Task { [weak self, loader] in
            let reloaded = await loader.reload(entry)
            guard let self, self.generation == generation else { return }
            retryTasks[path] = nil
            if let reloaded { state = state.applying(.entry(reloaded)) }
        }
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
        retryTasks.values.forEach { $0.cancel() }
        retryTasks = [:]
        isRefreshing = false
    }
}
