import CafecitoCore
import Foundation

public struct ConflictReader: Sendable {
    private let git: GitService
    private let versionLimit: Int

    public init(git: GitService, versionLimit: Int = ConflictContentClassifier.sizeLimit) {
        self.git = git
        self.versionLimit = max(0, versionLimit)
    }

    @concurrent
    public func read(path: GitPath, kind: ConflictKind, in folder: URL) async throws(ConflictError) -> ConflictVersions {
        do {
            let top = try await git.repositoryTop(of: folder)
            let output = try await git.run(["ls-files", "-u", "-z"], in: top)
            let stages = IndexStageParser.stages(for: path, in: try IndexStageParser.parse(output.standardOutputData))
            guard !stages.isEmpty else { throw ConflictError.notConflicted(path: path.display) }
            let base = try await version(stages[1], in: top)
            let ours = try await version(stages[2], in: top)
            let theirs = try await version(stages[3], in: top)
            let sides = try await ConflictOperationDetector(git: git).sides(in: top)
            return ConflictVersions(path: path, kind: kind, base: base, ours: ours, theirs: theirs,
                                    sides: sides, workingTree: ConflictWorkingTree.read(path, in: top, limit: versionLimit))
        } catch let error as ConflictError {
            throw error
        } catch let error as GitError {
            throw .git(error)
        } catch {
            throw .unsupported(error.localizedDescription)
        }
    }

    private func version(_ entry: IndexStageEntry?, in top: URL) async throws(GitError) -> ConflictVersion {
        guard let entry else { return .absent }
        let content: ConflictContent
        if entry.mode == "160000" {
            content = .submodule(objectID: entry.objectID)
        } else {
            let output = try await git.run(["--no-replace-objects", "cat-file", "-s", entry.objectID], in: top)
            guard let size = Int(output.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)), size >= 0 else {
                throw .unexpectedOutput
            }
            if size > versionLimit {
                content = .tooLarge(size: size)
            } else {
                let blob = try await git.run(["--no-replace-objects", "cat-file", "blob", entry.objectID], in: top).standardOutputData
                content = entry.mode == "120000"
                    ? .symlink(target: String(decoding: blob, as: UTF8.self))
                    : ConflictContentClassifier.classify(blob)
            }
        }
        return ConflictVersion(mode: entry.mode, objectID: entry.objectID, content: content)
    }
}
