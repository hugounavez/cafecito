import CafecitoCore
import Foundation

public struct CheckpointService: Sendable {
    private static let maxNameAttempts = 5

    private let git: GitService
    private let queue: RepositoryWriteQueue
    private let time: any TimeSource

    public init(git: GitService, queue: RepositoryWriteQueue = RepositoryWriteQueue(), time: any TimeSource = SystemTimeSource()) {
        self.git = git
        self.queue = queue
        self.time = time
    }

    @concurrent
    public func list(folder: URL) async -> Result<CheckpointList, CheckpointError> {
        do throws(GitError) {
            let output = try await git.run([
                "for-each-ref", "--count=\(CheckpointList.limit + 1)", "--sort=-refname", "--sort=-creatordate",
                "--format=" + CheckpointParser.format, CheckpointNaming.refPrefix,
            ], in: folder)
            let parsed = CheckpointParser.parse(output.standardOutput)
            guard try await hasHead(in: folder) else { return .success(parsed) }
            let merged = try await git.run([
                "for-each-ref", "--merged", "HEAD", "--format=%(refname)", CheckpointNaming.refPrefix,
            ], in: folder)
            let reachable = Set(merged.standardOutput.split(separator: "\n").map(String.init))
            var checkpoints = parsed.checkpoints
            for index in checkpoints.indices {
                guard reachable.contains(checkpoints[index].refName) else { continue }
                checkpoints[index].isAncestorOfHead = true
                if index < CheckpointList.reachLimit {
                    do throws(GitError) {
                        checkpoints[index].commitsAhead = try await commitsAhead(of: checkpoints[index].refName, in: folder)
                    } catch {
                        checkpoints[index].commitsAhead = nil
                    }
                }
            }
            return .success(CheckpointList(checkpoints: checkpoints, hasMore: parsed.hasMore, skippedCount: parsed.skippedCount))
        } catch {
            return .failure(CheckpointError(error))
        }
    }

    @concurrent
    public func create(label rawLabel: String, folder: URL) async -> Result<Checkpoint, CheckpointError> {
        let label = CheckpointNaming.normalizedLabel(rawLabel)
        do throws(CheckpointError) {
            let bare = try await run(["rev-parse", "--is-bare-repository"], in: folder)
            if bare.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines) == "true" {
                throw CheckpointError.bareRepository
            }
            let top: URL
            do throws(GitError) { top = try await git.repositoryTop(of: folder) } catch { throw CheckpointError(error) }
            return await queue.run(key: top.path) { [self] in
                do throws(CheckpointError) {
                    return .success(try await createLocked(label: label, in: top))
                } catch {
                    return .failure(error)
                }
            }
        } catch {
            return .failure(error)
        }
    }

    private func createLocked(label: String, in top: URL) async throws(CheckpointError) -> Checkpoint {
        guard try await hasHeadCommit(in: top) else { throw CheckpointError.unbornHead }
        if let operation = try await operationInProgress(in: top) { throw CheckpointError.operationInProgress(operation) }
        let symbolic = try await run(["symbolic-ref", "-q", "HEAD"], in: top, allowedStatuses: [0, 1])
        let headRef = symbolic.standardOutput.trimmingCharacters(in: .newlines)
        let branch = symbolic.status == 0 && headRef.hasPrefix("refs/heads/") ? String(headRef.dropFirst("refs/heads/".count)) : nil
        let message = CheckpointNaming.message(label: label, branch: branch)
        let date = time.now()
        for attempt in 1...Self.maxNameAttempts {
            let name = CheckpointNaming.tagName(label: label, at: date, attempt: attempt)
            let result = try await run(
                ["-c", "tag.gpgsign=false", "-c", "tag.forceSignAnnotated=false", "tag", "-a", "--cleanup=whitespace", "-m", message, name, "HEAD"], in: top, allowedStatuses: [0, 128],
            )
            if result.status == 0 { return try await read(name: name, in: top) }
            if result.standardError.contains("already exists") { continue }
            if CheckpointError.isIdentityProblem(result.standardError) {
                throw CheckpointError.identityMissing(gitMessage: result.standardError)
            }
            throw CheckpointError.git(.failed(status: result.status, message: result.standardError))
        }
        throw CheckpointError.nameTaken
    }

    private func read(name: String, in top: URL) async throws(CheckpointError) -> Checkpoint {
        let output = try await run(["for-each-ref", "--format=" + CheckpointParser.format, "refs/tags/" + name], in: top)
        guard var checkpoint = CheckpointParser.parse(output.standardOutput).checkpoints.first else {
            throw CheckpointError.unexpectedOutput
        }
        checkpoint.isAncestorOfHead = true
        checkpoint.commitsAhead = 0
        return checkpoint
    }

    private func hasHeadCommit(in folder: URL) async throws(CheckpointError) -> Bool {
        let output = try await run(["rev-parse", "--verify", "--quiet", "HEAD^{commit}"], in: folder, allowedStatuses: [0, 1])
        return output.status == 0
    }

    private func hasHead(in folder: URL) async throws(GitError) -> Bool {
        let output = try await git.run(["rev-parse", "--verify", "--quiet", "HEAD^{commit}"], in: folder, allowedStatuses: [0, 1])
        return output.status == 0
    }

    private func commitsAhead(of refName: String, in folder: URL) async throws(GitError) -> Int? {
        let output = try await git.run(["rev-list", "--count", refName + "..HEAD"], in: folder)
        return Int(output.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func operationInProgress(in top: URL) async throws(CheckpointError) -> String? {
        let names = ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge", "rebase-apply"]
        let labels = ["merge", "cherry-pick", "revert", "rebase", "rebase"]
        let output = try await run(["rev-parse", "--path-format=absolute"] + names.flatMap { ["--git-path", $0] }, in: top)
        var lines = output.standardOutput.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        guard lines.count == names.count, lines.allSatisfy({ $0.hasPrefix("/") }) else { throw CheckpointError.unexpectedOutput }
        for (path, label) in zip(lines, labels) where FileManager.default.fileExists(atPath: path) {
            return label
        }
        return nil
    }

    private func run(
        _ arguments: [String], in folder: URL, allowedStatuses: Set<Int32> = [0],
    ) async throws(CheckpointError) -> GitOutput {
        do throws(GitError) {
            return try await git.run(arguments, in: folder, allowedStatuses: allowedStatuses)
        } catch {
            throw CheckpointError(error)
        }
    }
}
