import CafecitoCore
import Foundation

public struct ChangesLoader: Sendable {
    private let git: GitService

    public init(git: GitService) {
        self.git = git
    }

    @concurrent
    public func load(folder: URL) async -> ChangesLoadState? {
        guard !Task.isCancelled else { return nil }
        do {
            let output = try await git.run(["-c", "core.fsmonitor=false", "status", "--porcelain=v1", "-z", "--untracked-files=normal"], in: folder)
            guard !Task.isCancelled else { return nil }
            let result = StatusParser.parseWithWarnings(output.standardOutputData)
            return .loaded(ChangesModel(entries: result.entries, warningCount: result.warnings.count))
        } catch {
            guard !Task.isCancelled else { return nil }
            switch error {
            case .cancelled: return nil
            case .notARepository(let folder): return .notARepository(folder: folder)
            default: return .gitFailed(message: error.message)
            }
        }
    }
}
