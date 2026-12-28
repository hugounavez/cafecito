import CafecitoCore
import Foundation

public struct WorktreeLister: Sendable {
    private let runner: any GitRunner

    public init(runner: any GitRunner) {
        self.runner = runner
    }

    public func worktrees(inFolder folder: URL) async throws(GitError) -> [Worktree] {
        let output = try await runner.run(["worktree", "list", "--porcelain"], in: folder)
        guard output.status == 0 else {
            if output.standardError.contains("not a git repository") {
                throw .notARepository(folder: folder.path)
            }
            throw .failed(status: output.status, message: output.standardError)
        }
        let worktrees = Worktree.parse(porcelain: output.standardOutput)
        guard !worktrees.isEmpty else { throw .unexpectedOutput }
        return worktrees
    }
}
