import CafecitoCore
import Foundation

public struct ConflictPreviewLoader: Sendable {
    private let reader: ConflictReader

    public init(git: GitService) {
        reader = ConflictReader(git: git)
    }

    init(reader: ConflictReader) {
        self.reader = reader
    }

    @concurrent
    public func load(row: ChangeRow, folder: URL) async -> ConflictPreviewState? {
        guard !Task.isCancelled else { return nil }
        guard let kind = row.conflictKind else { return .failed("This entry is not a recognised conflict.") }
        do {
            let versions = try await reader.read(path: row.gitPath, kind: kind, in: folder)
            guard !Task.isCancelled else { return nil }
            return .loaded(ConflictPreviewModel(versions: versions))
        } catch {
            guard !Task.isCancelled else { return nil }
            switch error {
            case .git(.cancelled): return nil
            case .notConflicted: return .notConflicted(row.displayPath)
            default: return .failed(error.errorDescription ?? "Could not read the conflict.")
            }
        }
    }
}
