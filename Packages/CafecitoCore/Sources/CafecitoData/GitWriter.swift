import CafecitoCore
import Foundation

public actor RepositoryWriteQueue {
    private var tails: [String: (id: UUID, task: Task<Void, Never>)] = [:]

    public init() {}

    public func run<T: Sendable>(key: String, _ operation: @escaping @Sendable () async -> T) async -> T {
        let previous = tails[key]?.task
        let id = UUID()
        let task = Task {
            await previous?.value
            return await operation()
        }
        let tail = Task { _ = await task.value }
        tails[key] = (id, tail)
        let result = await task.value
        if tails[key]?.id == id {
            tails[key] = nil
        }
        return result
    }
}

public struct GitWriteResult: Equatable, Sendable {
    public let failure: GitWriteFailure?
}

public struct GitWriter: Sendable {
    private let git: GitService
    private let queue: RepositoryWriteQueue

    public init(git: GitService, queue: RepositoryWriteQueue = RepositoryWriteQueue()) {
        self.git = git
        self.queue = queue
    }

    @concurrent
    public func perform(_ request: GitWriteRequest, folder: URL) async -> GitWriteResult {
        do throws(GitError) {
            let location = try await git.run(["rev-parse", "--show-toplevel"], in: folder)
            var path = location.standardOutput
            if path.hasSuffix("\n") { path.removeLast() }
            guard path.hasPrefix("/") else { throw GitError.unexpectedOutput }
            let top = URL(filePath: path, directoryHint: .isDirectory)
            return await queue.run(key: top.path) { [git] in
                do throws(GitError) {
                    let head = try await git.run(["rev-parse", "--verify", "--quiet", "HEAD"], in: top, allowedStatuses: [0, 1])
                    let plan = request.plan(hasHead: head.status == 0)
                    if !plan.unreadablePaths.isEmpty {
                        return GitWriteResult(failure: .unreadable(paths: plan.unreadablePaths))
                    }
                    for (index, command) in plan.commands.enumerated() {
                        do throws(GitError) {
                            _ = try await git.run(command.arguments, in: top)
                        } catch {
                            return GitWriteResult(failure: GitWriteFailure(
                                error: error, command: command, completedCommands: index, totalCommands: plan.commands.count,
                            ))
                        }
                    }
                    return GitWriteResult(failure: nil)
                } catch {
                    return GitWriteResult(failure: GitWriteFailure(
                        error: error, command: nil, completedCommands: 0, totalCommands: 0,
                    ))
                }
            }
        } catch {
            return GitWriteResult(failure: GitWriteFailure(
                error: error, command: nil, completedCommands: 0, totalCommands: 0,
            ))
        }
    }
}
