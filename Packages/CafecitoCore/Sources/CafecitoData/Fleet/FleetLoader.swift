import CafecitoCore
import Foundation

/// Lists the worktrees of a repository, then reads each one in parallel (at most `concurrency` at a time).
/// The stream yields `.listed` first (entries still loading), then one `.entry` per worktree as it completes,
/// then finishes. One worktree failing never hides the others. Ending iteration early cancels the work.
/// Tab attribution resolves symlinks synchronously while listing (a hung mount there delays `.listed`).
/// Timeouts rely on the runner honouring cancellation (ProcessGitRunner kills git). Entries carry the tab
/// snapshot given at load time; a screen should merge fresh tabs by id rather than trust it.
public struct FleetLoader: Sendable {
    public static let defaultLimit = 50

    private let git: GitService
    private let lister: WorktreeLister
    private let concurrency: Int
    private let timeout: Duration
    private let limit: Int
    private let directoryExists: @Sendable (String) -> Bool

    public init(
        runner: any GitRunner,
        concurrency: Int = 4,
        timeout: Duration = .seconds(20),
        limit: Int = FleetLoader.defaultLimit,
        directoryExists: @escaping @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
    ) {
        git = GitService(runner: runner)
        lister = WorktreeLister(runner: runner)
        self.concurrency = max(1, concurrency)
        self.timeout = timeout
        self.limit = max(1, limit)
        self.directoryExists = directoryExists
    }

    public func updates(folder: URL, tabs: [FleetTab] = [], currentFolder: String? = nil) -> AsyncStream<FleetUpdate> {
        AsyncStream { continuation in
            let task = Task {
                await run(folder: folder, tabs: tabs, currentFolder: currentFolder, continuation: continuation)
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(
        folder: URL,
        tabs: [FleetTab],
        currentFolder: String?,
        continuation: AsyncStream<FleetUpdate>.Continuation,
    ) async {
        let worktrees: [Worktree]
        do {
            let listing = try await withTimeout { try await lister.worktrees(inFolder: folder) }
            guard let listing else {
                continuation.yield(.listFailed(message: timeoutMessage))
                return
            }
            worktrees = listing
        } catch let error as GitError {
            if !Task.isCancelled { continuation.yield(.listFailed(message: error.message)) }
            return
        } catch {
            if !Task.isCancelled { continuation.yield(.listFailed(message: error.localizedDescription)) }
            return
        }
        guard !Task.isCancelled else { return }
        let all = initialEntries(worktrees, tabs: tabs, currentFolder: currentFolder)
        let shown = Array(all.prefix(limit))
        continuation.yield(.listed(entries: shown, hiddenCount: all.count - shown.count))

        let work = shown.filter { $0.state == .loading }
        var next = 0
        await withTaskGroup(of: FleetEntry?.self) { group in
            func startNext() {
                guard next < work.count, !Task.isCancelled else { return }
                let entry = work[next]
                next += 1
                group.addTask { await load(entry) }
            }
            for _ in 0 ..< min(concurrency, work.count) { startNext() }
            while let finished = await group.next() {
                if let finished { continuation.yield(.entry(finished)) }
                startNext()
            }
        }
    }

    /// Reads one worktree again (per-card Retry); nil means the task was cancelled.
    public func reload(_ entry: FleetEntry) async -> FleetEntry? {
        await load(entry)
    }

    private func initialEntries(_ worktrees: [Worktree], tabs: [FleetTab], currentFolder: String?) -> [FleetEntry] {
        let paths = worktrees.map(\.path)
        let names = FleetPlacement.displayNames(for: paths)
        let attributed = FleetPlacement.attribute(tabs: tabs, to: paths)
        let current = currentFolder.flatMap { WorktreeStartFolder.containing(folder: $0, worktreePaths: paths) }
        let entries = worktrees.enumerated().map { index, worktree in
            let state: FleetLoadState = if worktree.head == .bare {
                .loaded
            } else {
                .loading
            }
            return FleetEntry(
                worktree: worktree,
                displayName: names[worktree.path] ?? worktree.folderName,
                isMain: index == 0,
                isCurrent: worktree.path == current,
                tabs: attributed[worktree.path] ?? [],
                state: state,
            )
        }
        return FleetPlacement.sorted(entries)
    }

    /// Runs the blocking check on a dispatch thread so a hung mount costs the timeout, not a cooperative thread forever.
    private func folderExists(_ path: String) async -> Bool? {
        let check = directoryExists
        let components = timeout.components
        let seconds = Double(components.seconds) + Double(components.attoseconds) / 1e18
        return await withCheckedContinuation { continuation in
            let gate = OnceGate()
            DispatchQueue.global().async {
                let result = check(path)
                if gate.claim() { continuation.resume(returning: result) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
                if gate.claim() { continuation.resume(returning: nil) }
            }
        }
    }

    private var timeoutMessage: String {
        let seconds = timeout.components.seconds + (timeout.components.attoseconds > 0 ? 1 : 0)
        return GitError.timedOut(seconds: Int(max(1, seconds))).message
    }

    /// nil means the whole load was cancelled.
    private func load(_ entry: FleetEntry) async -> FleetEntry? {
        var result = entry
        do {
            // Checked here, not while listing: a stale network mount must not block the whole fleet.
            let exists = await folderExists(entry.path)
            guard !Task.isCancelled else { return nil }
            guard let exists else {
                result.state = .failed(timeoutMessage)
                return result
            }
            if !exists {
                result.state = .missing
                return result
            }
            let loaded = try await withTimeout { try await details(of: entry) }
            guard !Task.isCancelled else { return nil }
            guard let loaded else {
                result.state = .failed(timeoutMessage)
                return result
            }
            return loaded
        } catch is CancellationError {
            return nil
        } catch let error as GitError {
            if error == .cancelled || Task.isCancelled { return nil }
            result.state = .failed(error.message)
            return result
        } catch {
            result.state = .failed(error.localizedDescription)
            return result
        }
    }

    private func details(of entry: FleetEntry) async throws -> FleetEntry {
        let url = URL(filePath: entry.path, directoryHint: .isDirectory)
        let status = try await git.run(
            ["-c", "core.fsmonitor=false", "status", "--porcelain=v1", "-z", "--branch", "--ahead-behind", "--untracked-files=normal"],
            in: url,
        )
        let parsed = FleetStatus.parse(status.standardOutputData)
        var result = entry
        result.dirty = parsed.dirty
        result.tracking = parsed.tracking
        result.lastCommit = try await lastCommit(in: url)
        result.state = .loaded
        return result
    }

    /// A branch without commits has no last commit; any other git failure is reported on the entry.
    private func lastCommit(in folder: URL) async throws -> LastCommit? {
        do {
            let output = try await git.run(["log", "-1", "--format=%h%x1f%s%x1f%ct"], in: folder)
            let fields = output.standardOutput.trimmingCharacters(in: .newlines).split(separator: "\u{1f}", omittingEmptySubsequences: false)
            guard fields.count == 3, let seconds = TimeInterval(fields[2]) else { return nil }
            return LastCommit(shortHash: String(fields[0]), subject: String(fields[1]), date: Date(timeIntervalSince1970: seconds))
        } catch let GitError.failed(_, message) where message.contains("does not have any commits yet") {
            return nil
        }
    }

    /// nil means the timeout won.
    private func withTimeout<T: Sendable>(_ body: @escaping @Sendable () async throws -> T) async throws -> T? {
        try await withThrowingTaskGroup(of: T?.self) { group in
            group.addTask { try await body() }
            group.addTask {
                try await Task.sleep(for: timeout)
                return nil
            }
            defer { group.cancelAll() }
            return try await group.next() ?? nil
        }
    }
}

private final class OnceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.withLock {
            defer { claimed = true }
            return !claimed
        }
    }
}
