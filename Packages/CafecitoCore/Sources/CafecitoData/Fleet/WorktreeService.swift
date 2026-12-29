import CafecitoCore
import Foundation
import Darwin

public struct WorktreeWriteOutcome: Equatable, Sendable {
    public let failure: GitWriteFailure?
    public let message: String?
    public let createdPath: String?
    // True when a removal changed the repository or its result is uncertain, so an old confirmation is obsolete.
    public let stateChanged: Bool

    init(failure: GitWriteFailure? = nil, message: String? = nil, createdPath: String? = nil, stateChanged: Bool = false) {
        self.stateChanged = stateChanged
        self.failure = failure
        self.message = message
        self.createdPath = createdPath
    }
}

struct WorktreeDestinationInspector {
    static func resolve(_ path: String) -> String {
        let url = URL(filePath: path)
        if let resolved = url.path.withCString({ realpath($0, nil) }) {
            defer { free(resolved) }
            return String(cString: resolved)
        }
        let parent = url.deletingLastPathComponent()
        guard parent.path != url.path else { return url.standardizedFileURL.path }
        return URL(filePath: resolve(parent.path)).appending(path: url.lastPathComponent).standardizedFileURL.path
    }

    static func inspect(_ path: String) throws -> (DestinationKind, Bool, Bool) {
        let fm = FileManager.default
        let parent = URL(filePath: path).deletingLastPathComponent().path
        var directory: ObjCBool = false
        let parentExists = fm.fileExists(atPath: parent, isDirectory: &directory) && directory.boolValue
        let writable = parentExists && fm.isWritableFile(atPath: parent)
        let kind: DestinationKind
        if fm.fileExists(atPath: path, isDirectory: &directory) {
            if directory.boolValue {
                kind = try fm.contentsOfDirectory(atPath: path).isEmpty ? .emptyDirectory : .nonEmptyDirectory
            } else {
                let attributes = try fm.attributesOfItem(atPath: path)
                kind = attributes[.type] as? FileAttributeType == .typeRegular ? .file : .other
            }
        } else {
            var info = stat()
            if lstat(path, &info) == 0 {
                kind = .other
            } else if errno == ENOENT || errno == ENOTDIR {
                kind = .missing
            } else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
        return (kind, parentExists, writable)
    }
}

public struct WorktreeService: Sendable {
    private let git: GitService
    private let queue: RepositoryWriteQueue

    public init(git: GitService, queue: RepositoryWriteQueue) {
        self.git = git
        self.queue = queue
    }

    private func failure(_ error: any Error) -> GitWriteFailure {
        if let error = error as? GitError {
            return GitWriteFailure(error: error, command: nil, completedCommands: 0, totalCommands: 1, preserveStandardError: true)
        }
        return .report(error.localizedDescription)
    }

    private func list(in top: URL) async throws(GitError) -> [Worktree] {
        let output = try await git.run(["worktree", "list", "--porcelain"], in: top)
        let trees = Worktree.parse(porcelain: output.standardOutput)
        guard !trees.isEmpty else { throw .unexpectedOutput }
        return trees
    }

    // Linked worktrees share one repository, so writes are serialized per common git directory, not per working folder.
    private func queueKey(for top: URL) async throws(GitError) -> String {
        let common = try await git.run(["rev-parse", "--path-format=absolute", "--git-common-dir"], in: top)
        return WorktreeDestinationInspector.resolve(common.standardOutput.trimmingCharacters(in: .newlines))
    }

    @concurrent
    public func addFacts(input: WorktreeAddInput, folder: URL) async -> Result<WorktreeAddFacts, GitWriteFailure> {
        do {
            let top = try await git.repositoryTop(of: folder)
            let refs = try await git.run(["for-each-ref", "--format=%(refname)", "refs/heads"], in: top)
            let branches = Set(refs.standardOutput.split(separator: "\n").map { String($0.dropFirst("refs/heads/".count)) })
            let trees = try await list(in: top)
            let checkedOut = Set(trees.compactMap { tree -> String? in
                if case .branch(let branch) = tree.head { return branch }
                return nil
            })
            let common = try await git.run(["rev-parse", "--path-format=absolute", "--git-common-dir"], in: top)
            var branchAccepted: Bool?
            var commitAccepted: Bool?
            if input.mode == .newBranch, WorktreeAddPlan.branchNameProblems(input.branchName).isEmpty {
                let result = try await git.run(["check-ref-format", "--branch", input.branchName], in: top, allowedStatuses: [0, 128])
                branchAccepted = result.status == 0
            }
            if input.mode != .existingBranch, !input.startPoint.isEmpty, !input.startPoint.hasPrefix("-") {
                let result = try await git.run(["rev-parse", "--verify", "--quiet", input.startPoint + "^{commit}"], in: top, allowedStatuses: [0, 1, 128])
                commitAccepted = result.status == 0
            }
            let path = input.destination.hasPrefix("/") ? WorktreeDestinationInspector.resolve(input.destination) : input.destination
            let (kind, exists, writable) = input.destination.hasPrefix("/") ? try WorktreeDestinationInspector.inspect(path) : (.missing, false, false)
            return .success(WorktreeAddFacts(
                existingBranches: branches, branchesCheckedOutElsewhere: checkedOut,
                worktreePaths: trees.map { WorktreeDestinationInspector.resolve($0.path) },
                gitDirectory: WorktreeDestinationInspector.resolve(common.standardOutput.trimmingCharacters(in: .newlines)),
                resolvedDestination: path, destinationKind: kind, parentExists: exists, parentIsWritable: writable,
                branchNameAccepted: branchAccepted, commitAccepted: commitAccepted,
            ))
        } catch {
            return .failure(failure(error))
        }
    }

    @concurrent
    public func add(plan: WorktreeAddPlan, folder: URL) async -> WorktreeWriteOutcome {
        do {
            let top = try await git.repositoryTop(of: folder)
            return await queue.run(key: try await queueKey(for: top)) {
                do {
                    let facts = try await addFacts(input: plan.input, folder: top).get()
                    let fresh = WorktreeAddPlan(input: plan.input, facts: facts)
                    guard fresh.isReady else {
                        return WorktreeWriteOutcome(failure: .report(fresh.problems.map(\.message).joined(separator: "\n")))
                    }
                    guard plan.isReady, plan.arguments == fresh.arguments else {
                        return WorktreeWriteOutcome(failure: .report("The destination changed or validation is incomplete. Refresh and try again."))
                    }
                    _ = try await git.run(fresh.arguments, in: top)
                    return WorktreeWriteOutcome(message: "Worktree created.", createdPath: facts.resolvedDestination)
                } catch let error as GitWriteFailure {
                    return WorktreeWriteOutcome(failure: error)
                } catch {
                    return WorktreeWriteOutcome(failure: failure(error))
                }
            }
        } catch {
            return WorktreeWriteOutcome(failure: failure(error))
        }
    }

    @concurrent
    public func prepareRemove(entry: FleetEntry, folder: URL) async -> Result<WorktreeRemoveSnapshot, GitWriteFailure> {
        do {
            let url = URL(filePath: entry.path, directoryHint: .isDirectory)
            let top = try await git.repositoryTop(of: url)
            guard WorktreeDestinationInspector.resolve(top.path) == WorktreeDestinationInspector.resolve(entry.path) else {
                return .failure(.report(WorktreeRemoveRefusal.stale.message))
            }
            let status = try await git.run(["-c", "core.fsmonitor=false", "status", "--porcelain=v1", "-z", "--untracked-files=all", "--ignored=traditional"], in: url)
            let parsed = StatusParser.parseWithWarnings(status.standardOutputData)
            guard parsed.warnings.isEmpty else { return .failure(.report("Could not read the complete worktree status.")) }
            let operation = try await GitOperationProbe(git: git, isStrict: true).current(in: url)
            let changed = parsed.entries.filter { !$0.isIgnored }
            var unreachable: String?
            // Read from git, not from the card, which may predate a checkout --detach.
            let symbolic = try await git.run(["symbolic-ref", "--quiet", "HEAD"], in: url, allowedStatuses: [0, 1])
            let isDetached = symbolic.status == 1
            if isDetached {
                let head = try await git.run(["rev-parse", "--verify", "--quiet", "HEAD"], in: url, allowedStatuses: [0, 1])
                if head.status == 0 {
                    let orphan = try await git.run(["rev-list", "-1", "HEAD", "--not", "--branches", "--tags", "--remotes"], in: url)
                    if !orphan.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        unreachable = String(head.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines).prefix(7))
                    }
                }
            }
            return .success(WorktreeRemoveSnapshot(
                dirty: DirtyCounts(entries: parsed.entries), files: changed.map(\.path), operation: operation,
                ignored: parsed.entries.filter(\.isIgnored).map(\.path), unreachableHead: unreachable,
                stamps: changed.map { Self.stamp(of: $0.path, in: url) }, isDetached: isDetached,
            ))
        } catch {
            return .failure(failure(error))
        }
    }

    private static func stamp(of path: String, in folder: URL) -> String {
        var info = stat()
        guard lstat(folder.appending(path: path).path, &info) == 0 else { return path + ":gone" }
        return "\(path):\(info.st_size):\(info.st_mtimespec.tv_sec).\(info.st_mtimespec.tv_nsec)"
    }

    // The typed name is checked here too, so no caller can force-remove without it.
    @concurrent
    public func remove(
        plan: WorktreeRemovePlan, typedName: String, shown: WorktreeRemoveSnapshot, folder: URL,
    ) async -> WorktreeWriteOutcome {
        if let refusal = plan.refusal { return .init(failure: .report(refusal.message)) }
        do {
            let top = try await git.repositoryTop(of: folder)
            // Also hold the removed folder's own key, so Stage/Discard in that folder cannot interleave.
            let worktreeKey = WorktreeDestinationInspector.resolve(plan.entry.path)
            return await queue.run(key: try await queueKey(for: top)) {
                await queue.run(key: worktreeKey) {
                    do {
                        let fresh = try await prepareRemove(entry: plan.entry, folder: top).get()
                        guard !plan.isStale(shown: shown, fresh: fresh) else {
                            return WorktreeWriteOutcome(failure: .report(WorktreeRemoveRefusal.stale.message))
                        }
                        let level: WorktreeRemoveConfirmation.Level
                        switch plan.confirmation(for: fresh) {
                        case .failure(let refusal): return WorktreeWriteOutcome(failure: .report(refusal.message))
                        case .success(let confirmation):
                            guard !confirmation.requiresTypedName || confirmation.accepts(typedName: typedName) else {
                                return WorktreeWriteOutcome(failure: .report("The typed name does not match \(plan.entry.worktree.folderName)."))
                            }
                            level = confirmation.level
                        }
                        let trees = try await list(in: top)
                        let path = WorktreeDestinationInspector.resolve(plan.entry.path)
                        guard let index = trees.firstIndex(where: { WorktreeDestinationInspector.resolve($0.path) == path }) else {
                            return WorktreeWriteOutcome(failure: .report(WorktreeRemoveRefusal.stale.message))
                        }
                        if index == 0 { return WorktreeWriteOutcome(failure: .report(WorktreeRemoveRefusal.isMain.message)) }
                        if trees[index].isLocked {
                            return WorktreeWriteOutcome(failure: .report(WorktreeRemoveRefusal.isLocked(reason: trees[index].lockReason).message))
                        }
                        var writeFailure: GitWriteFailure?
                        do {
                            _ = try await git.run(plan.arguments(level: level), in: top)
                        } catch {
                            writeFailure = failure(error)
                        }
                        return await removalOutcome(path: path, top: top, writeFailure: writeFailure)
                    } catch let error as GitWriteFailure {
                        return WorktreeWriteOutcome(failure: error)
                    } catch {
                        return WorktreeWriteOutcome(failure: failure(error))
                    }
                }
            }
        } catch {
            return .init(failure: failure(error))
        }
    }

    private func removalOutcome(path: String, top: URL, writeFailure: GitWriteFailure?) async -> WorktreeWriteOutcome {
        let exists = FileManager.default.fileExists(atPath: path)
        do {
            let registered = try await list(in: top).contains { WorktreeDestinationInspector.resolve($0.path) == path }
            let message: String
            switch (registered, exists) {
            case (false, true): message = "git removed the worktree registration but the folder \(path) still exists (it could not be deleted)"
            case (true, true): message = "the worktree is still registered and the folder still exists"
            case (true, false): message = "the folder was deleted but the worktree is still registered (run Prune)"
            case (false, false): message = "The worktree registration and folder were removed."
            }
            if let writeFailure { return .init(failure: .report(writeFailure.message + "\nCurrent state: " + message), message: message, stateChanged: true) }
            return .init(failure: registered || exists ? .report(message) : nil, message: message, stateChanged: !(registered && exists))
        } catch {
            let message = "Could not verify worktree registration: " + failure(error).message + "\nFolder \(path) " + (exists ? "still exists." : "is missing.")
            return .init(failure: .report((writeFailure.map { $0.message + "\n" } ?? "") + message), message: message, stateChanged: true)
        }
    }

    @concurrent
    public func pruneListing(folder: URL) async -> Result<WorktreePruneListing, GitWriteFailure> {
        await executePrune(folder: folder, dryRun: true)
    }

    @concurrent
    public func prune(confirmed: WorktreePruneListing, folder: URL) async -> Result<(WorktreePruneListing, String), GitWriteFailure> {
        await executePrune(folder: folder, dryRun: false, confirmed: confirmed).map { ($0, WorktreePrunePlan.summary(of: $0)) }
    }

    private func executePrune(folder: URL, dryRun: Bool, confirmed: WorktreePruneListing? = nil) async -> Result<WorktreePruneListing, GitWriteFailure> {
        do {
            let top = try await git.repositoryTop(of: folder)
            return await queue.run(key: try await queueKey(for: top)) {
                do {
                    if let confirmed {
                        let now = try await git.run(WorktreePrunePlan.arguments(dryRun: true), in: top)
                        let current = WorktreePrunePlan.parse(output: now.standardOutput + "\n" + now.standardError)
                        guard current == confirmed else {
                            return .failure(.report("The list of stale worktrees changed since you confirmed it. Nothing was pruned; try again."))
                        }
                    }
                    let output = try await git.run(WorktreePrunePlan.arguments(dryRun: dryRun), in: top)
                    return .success(WorktreePrunePlan.parse(output: output.standardOutput + "\n" + output.standardError))
                } catch {
                    return .failure(failure(error))
                }
            }
        } catch {
            return .failure(failure(error))
        }
    }
}
