import CafecitoCore
import Foundation

public struct RollbackService: Sendable {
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
    public func assess(_ checkpoint: Checkpoint, folder: URL) async -> Result<RollbackPlan, RollbackError> {
        await locked(folder: folder) { (top) async throws(RollbackError) in try await evaluate(checkpoint, top: top) }
    }

    @concurrent
    public func rollBack(to plan: RollbackPlan, checkpoint: Checkpoint, folder: URL) async -> Result<RollbackPlan, RollbackError> {
        await locked(folder: folder) { (top) async throws(RollbackError) in
            switch try await evaluate(checkpoint, top: top) {
            case .failure(let error): return .failure(error)
            case .success(let fresh):
                guard fresh.isSameOperation(as: plan) else { return .failure(.stale) }
            }
            return try await perform(plan, top: top)
        }
    }

    private func locked(
        folder: URL, _ body: @escaping @Sendable (URL) async throws(RollbackError) -> Result<RollbackPlan, RollbackError>,
    ) async -> Result<RollbackPlan, RollbackError> {
        let top: URL
        do throws(GitError) { top = try await git.repositoryTop(of: folder) } catch { return .failure(.git(error.message)) }
        return await queue.run(key: top.path) {
            do throws(RollbackError) { return try await body(top) } catch { return .failure(error) }
        }
    }

    private func perform(_ plan: RollbackPlan, top: URL) async throws(RollbackError) -> Result<RollbackPlan, RollbackError> {
        let tag = plan.safetyTagName
        do throws(GitError) {
            _ = try await git.run([
                "-c", "tag.gpgsign=false", "-c", "tag.forceSignAnnotated=false",
                "tag", "-a", "--cleanup=whitespace", "-m", CheckpointNaming.rollbackTagMessage(label: plan.checkpointLabel),
                tag, plan.headCommit,
            ], in: top)
            guard try await resolve("refs/tags/\(tag)", in: top) == plan.headCommit else {
                throw GitError.unexpectedOutput
            }
        } catch {
            let hint = CheckpointError.isIdentityProblem(error.message)
                ? " Set your Git name and email (git config user.name, git config user.email)." : ""
            throw .safetyTagFailed(tag: tag, message: error.message + hint)
        }
        let unchangedSinceTag: Bool
        do throws(GitError) {
            let symbolic = try await git.run(["symbolic-ref", "-q", "HEAD"], in: top, allowedStatuses: [0, 1])
            unchangedSinceTag = try await resolve("HEAD", in: top) == plan.headCommit
                && symbolic.standardOutput.trimmingCharacters(in: .newlines) == "refs/heads/" + plan.branch
        } catch {
            throw .git(error.message)
        }
        guard unchangedSinceTag else { throw .stale }
        do throws(GitError) {
            _ = try await git.run(["reset", "--keep", plan.checkpointCommit], in: top)
        } catch {
            let text = GitWriteFailure(error: error, command: nil, completedCommands: 0, totalCommands: 0).message
            throw .resetFailed(message: text, aftermath: await aftermath(of: plan, in: top), tag: tag)
        }
        let head: String?
        do throws(GitError) { head = try await resolve("HEAD", in: top) } catch { head = nil }
        guard head == plan.checkpointCommit else { throw .notVerified(actual: head ?? "unknown", tag: tag) }
        return .success(plan)
    }

    private func aftermath(of plan: RollbackPlan, in top: URL) async -> ResetAftermath {
        // An unreadable HEAD or status is reported as unknown, the most cautious wording.
        guard (try? await resolve("HEAD", in: top)) == plan.headCommit else { return .unknown }
        guard let status = try? await git.run(["status", "--porcelain", "--untracked-files=normal"], in: top) else { return .unknown }
        return status.standardOutput.isEmpty ? .untouched : .headKeptFilesChanged
    }

    private func evaluate(_ checkpoint: Checkpoint, top: URL) async throws(RollbackError) -> Result<RollbackPlan, RollbackError> {
        do throws(GitError) {
            let headCommit = try await resolve("HEAD", in: top)
            var inputs = RollbackInputs(
                head: .unborn, changes: ChangesModel(entries: []), checkpointLabel: checkpoint.label,
                checkpointCommit: nil, headCommit: headCommit, isAncestorOfHead: false, commitsToRemove: 0, safetyTagName: "",
            )
            guard let headCommit else { return decide(inputs) }
            let symbolic = try await git.run(["symbolic-ref", "-q", "HEAD"], in: top, allowedStatuses: [0, 1])
            let ref = symbolic.standardOutput.trimmingCharacters(in: .newlines)
            inputs.head = symbolic.status == 0 && ref.hasPrefix("refs/heads/")
                ? .branch(name: String(ref.dropFirst("refs/heads/".count)), commit: headCommit) : .detached
            guard case .branch = inputs.head else { return decide(inputs) }
            inputs.operation = try await GitOperationProbe(git: git, isStrict: true).current(in: top)
            switch await ChangesLoader(git: git).load(folder: top) {
            case .loaded(let model): inputs.changes = model
            case let state: throw GitError.failed(status: 1, message: state?.message ?? "Could not read the repository status.")
            }
            inputs.checkpointCommit = try await resolve(checkpoint.refName, in: top)
            guard let commit = inputs.checkpointCommit else { return decide(inputs) }
            guard commit == checkpoint.commit else { return .failure(.stale) }
            let ancestor = try await git.run(["merge-base", "--is-ancestor", commit, headCommit], in: top, allowedStatuses: [0, 1])
            inputs.isAncestorOfHead = ancestor.status == 0
            if inputs.isAncestorOfHead, commit != headCommit {
                let range = commit + ".." + headCommit
                let count = try await git.run(["rev-list", "--count", range], in: top)
                guard let parsed = Int(count.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                    throw GitError.unexpectedOutput
                }
                inputs.commitsToRemove = parsed
                let subjects = try await git.run(["log", "--format=%s", "--max-count=\(RollbackPlan.subjectLimit)", range], in: top)
                inputs.subjects = subjects.standardOutput.split(separator: "\n").map(String.init)
            }
            inputs.safetyTagName = try await freeSafetyTagName(in: top)
            return decide(inputs)
        } catch {
            throw .git(error.message)
        }
    }

    private func decide(_ inputs: RollbackInputs) -> Result<RollbackPlan, RollbackError> {
        RollbackPlan.decide(inputs).mapError { .refused($0) }
    }

    private func resolve(_ name: String, in top: URL) async throws(GitError) -> String? {
        let output = try await git.run(["rev-parse", "--verify", "--quiet", name + "^{commit}"], in: top, allowedStatuses: [0, 1])
        let sha = output.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        return output.status == 0 && !sha.isEmpty ? sha : nil
    }

    private func freeSafetyTagName(in top: URL) async throws(GitError) -> String {
        let date = time.now()
        for attempt in 1...Self.maxNameAttempts {
            let name = CheckpointNaming.rollbackTagName(at: date, attempt: attempt)
            let existing = try await git.run(["show-ref", "--verify", "--quiet", "refs/tags/" + name], in: top, allowedStatuses: [0, 1])
            if existing.status == 1 { return name }
        }
        throw GitError.failed(status: 1, message: "Could not find a free name for the safety tag. Try again in a moment.")
    }
}
