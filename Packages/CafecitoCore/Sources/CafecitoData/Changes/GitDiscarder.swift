import CafecitoCore
import Foundation

public struct GitDiscarder: Sendable {
    private let git: GitService
    private let queue: RepositoryWriteQueue

    public init(git: GitService, queue: RepositoryWriteQueue) {
        self.git = git
        self.queue = queue
    }

    @concurrent
    public func prepare(_ plan: DiscardPlan, folder: URL) async -> Result<DiscardPlan, DiscardRefusal> {
        do {
            let top = try await git.repositoryTop(of: folder)
            return await queue.run(key: top.path) {
                do {
                    return try await DiscardSnapshotter.capture(plan: plan, top: top, git: git)
                        .map { plan.with(snapshot: $0) }
                } catch {
                    return .failure(.stale)
                }
            }
        } catch {
            return .failure(.stale)
        }
    }

    @concurrent
    public func perform(_ plan: DiscardPlan, folder: URL) async -> DiscardOutcome {
        let paths = plan.commands().flatMap(\.paths).map(\.display)
        guard plan.snapshot != nil else {
            return DiscardOutcome(discarded: [], notDiscarded: paths, refusal: .stale)
        }
        do throws(GitError) {
            let top = try await git.repositoryTop(of: folder)
            return await queue.run(key: top.path) {
                await execute(plan, top: top)
            }
        } catch {
            return DiscardOutcome(discarded: [], notDiscarded: paths, failure: GitWriteFailure(
                error: error, command: nil, completedCommands: 0, totalCommands: 0,
            ))
        }
    }

    @concurrent
    private func execute(_ plan: DiscardPlan, top: URL) async -> DiscardOutcome {
        let commands = plan.commands()
        let paths = commands.flatMap(\.paths)
        let state = await ChangesLoader(git: git).load(folder: top)
        guard case .loaded(let fresh) = state else {
            return DiscardOutcome(discarded: [], notDiscarded: paths.map(\.display),
                                  failure: .report(state?.message ?? "Could not refresh repository status."))
        }
        if let refusal = plan.verify(against: fresh) {
            return DiscardOutcome(discarded: [], notDiscarded: paths.map(\.display), refusal: refusal)
        }
        guard fresh.warningCount == 0 else {
            return DiscardOutcome(discarded: [], notDiscarded: paths.map(\.display), refusal: .stale)
        }
        for path in paths where !RepositoryPathGuard.contains(path, in: top) {
            return DiscardOutcome(discarded: [], notDiscarded: paths.map(\.display), refusal: .unsafePath(path))
        }
        do throws(GitError) {
            switch try await DiscardSnapshotter.capture(plan: plan, top: top, git: git) {
            case .failure(let refusal):
                return DiscardOutcome(discarded: [], notDiscarded: paths.map(\.display), refusal: refusal)
            case .success(let snapshot):
                guard snapshot == plan.snapshot else {
                    return DiscardOutcome(discarded: [], notDiscarded: paths.map(\.display), refusal: .stale)
                }
            }
        } catch {
            return DiscardOutcome(discarded: [], notDiscarded: paths.map(\.display), failure: GitWriteFailure(
                error: error, command: nil, completedCommands: 0, totalCommands: commands.count,
            ))
        }
        var discarded: [String] = []
        for (index, command) in commands.enumerated() {
            do throws(GitError) {
                let output = try await git.run(command.arguments, in: top)
                if plan.kind == .untracked {
                    let remaining = command.paths.filter { RepositoryPathGuard.remains($0, in: top) }
                    discarded += command.paths.filter { !remaining.contains($0) }.map(\.display)
                    if !remaining.isEmpty {
                        let later = commands.dropFirst(index + 1).flatMap(\.paths)
                        let message = "Some paths remain. They may contain ignored files or nested Git repositories."
                        return DiscardOutcome(discarded: discarded, notDiscarded: (remaining + later).map(\.display),
                                              failure: .report(message + (output.standardError.isEmpty ? "" : "\n" + output.standardError)))
                    }
                } else {
                    discarded += command.paths.map(\.display)
                }
            } catch {
                return DiscardOutcome(discarded: discarded, notDiscarded: commands.dropFirst(index).flatMap(\.paths).map(\.display),
                                      failure: GitWriteFailure(error: error, command: command,
                                                               completedCommands: index, totalCommands: commands.count))
            }
        }
        return DiscardOutcome(discarded: discarded, notDiscarded: [])
    }
}
