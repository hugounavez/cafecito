import CafecitoCore
import CafecitoData
import Foundation
import Testing

private func gitWorks() -> Bool {
    let process = Process()
    process.executableURL = URL(filePath: "/usr/bin/git")
    process.arguments = ["--version"]
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    } catch {
        return false
    }
}

private struct FixedTime: TimeSource {
    let date: Date
    func now() -> Date { date }
}

@Suite(.enabled(if: gitWorks(), "git is not installed"))
struct RollbackServiceRealRepositoryTests {
    private struct Fixture {
        let folder: URL
        let git: GitService
        let checkpoints: CheckpointService
        let rollback: RollbackService

        func write(_ name: String, _ text: String) throws {
            try Data(text.utf8).write(to: folder.appending(path: name))
        }

        func read(_ name: String) throws -> String {
            try String(contentsOf: folder.appending(path: name), encoding: .utf8)
        }

        func commit(_ name: String, _ text: String? = nil) async throws {
            try write(name, text ?? "\(name)\n")
            _ = try await git.run(["add", "--", name], in: folder)
            _ = try await git.run(["commit", "-m", "add \(name)"], in: folder)
        }

        func head() async throws -> String {
            try await git.run(["rev-parse", "HEAD"], in: folder).standardOutput.trimmingCharacters(in: .newlines)
        }

        func status() async throws -> String {
            try await git.run(["status", "--porcelain=v1", "--untracked-files=normal"], in: folder).standardOutput
        }

        func tags(_ pattern: String) async throws -> [String] {
            try await git.run(["tag", "--list", pattern], in: folder).standardOutput.split(separator: "\n").map(String.init)
        }

        func checkpoint(_ label: String) async throws -> Checkpoint {
            try await checkpoints.create(label: label, folder: folder).get()
        }
    }

    private let moment = Date(timeIntervalSince1970: 1_700_000_000)

    private func isolated(_ folder: URL) -> [String: String] {
        [
            "HOME": folder.path, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_TRACE": "0", "GIT_TRACE2": "0",
        ]
    }

    private func withRepository(_ body: (Fixture) async throws -> Void) async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: isolated(folder)))
            _ = try await git.run(["init", "--template=", "-b", "main"], in: folder)
            for (key, value) in [
                ("user.name", "Test"), ("user.email", "test@example.com"), ("commit.gpgsign", "false"), ("tag.gpgsign", "false"),
            ] {
                _ = try await git.run(["config", key, value], in: folder)
            }
            let queue = RepositoryWriteQueue()
            let time = FixedTime(date: moment)
            try await body(Fixture(
                folder: folder, git: git, checkpoints: CheckpointService(git: git, queue: queue, time: time),
                rollback: RollbackService(git: git, queue: queue, time: time),
            ))
        }
    }

    private func refusal(_ result: Result<RollbackPlan, RollbackError>) -> RollbackRefusal? {
        if case let .failure(.refused(refusal)) = result { refusal } else { nil }
    }

    private func twoCommitsAfterACheckpoint(_ repo: Fixture) async throws -> (Checkpoint, String) {
        try await repo.commit("a")
        let checkpoint = try await repo.checkpoint("Before the agent")
        try await repo.commit("b")
        try await repo.commit("c")
        return try await (checkpoint, repo.head())
    }

    @Test func `rolls back two commits and keeps the old head reachable`() async throws {
        try await withRepository { repo in
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)

            let plan = try await repo.rollback.assess(checkpoint, folder: repo.folder).get()
            #expect(plan.commitsToRemove == 2)
            #expect(plan.subjects == ["add c", "add b"])
            #expect(plan.branch == "main")
            #expect(plan.safetyTagName == "cafecito/before-rollback/20231114-221320")

            _ = try await repo.rollback.rollBack(to: plan, checkpoint: checkpoint, folder: repo.folder).get()

            #expect(try await repo.head() == checkpoint.commit)
            #expect(try await repo.status() == "")
            #expect(FileManager.default.fileExists(atPath: repo.folder.appending(path: "a").path))
            #expect(!FileManager.default.fileExists(atPath: repo.folder.appending(path: "b").path))
            #expect(!FileManager.default.fileExists(atPath: repo.folder.appending(path: "c").path))
            let tag = "refs/tags/" + plan.safetyTagName
            #expect(try await repo.git.run(["rev-parse", tag + "^{commit}"], in: repo.folder).standardOutput.trimmingCharacters(in: .newlines) == oldHead)
            #expect(try await repo.git.run(["cat-file", "-t", tag], in: repo.folder).standardOutput == "tag\n")
            let message = try await repo.git.run(["tag", "-l", "--format=%(contents:subject)", plan.safetyTagName], in: repo.folder)
            #expect(message.standardOutput == "Created before rolling back to Before the agent\n")
            let branch = try await repo.git.run(["symbolic-ref", "--short", "HEAD"], in: repo.folder).standardOutput
            #expect(branch == "main\n")
        }
    }

    @Test func `refuses each kind of uncommitted change and leaves everything alone`() async throws {
        try await withRepository { repo in
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)
            let dirtyings: [(String, () async throws -> Void)] = [
                ("modified", { try repo.write("a", "edited\n") }),
                ("staged", {
                    try repo.write("a", "staged\n")
                    _ = try await repo.git.run(["add", "a"], in: repo.folder)
                }),
                ("untracked", { try repo.write("new.txt", "mine\n") }),
            ]
            for (name, makeDirty) in dirtyings {
                _ = try await repo.git.run(["reset", "--hard", "HEAD"], in: repo.folder)
                _ = try await repo.git.run(["clean", "-fd"], in: repo.folder)
                try await makeDirty()
                let before = try await repo.status()

                let result = await repo.rollback.assess(checkpoint, folder: repo.folder)

                guard case let .uncommittedChanges(count, _, _) = refusal(result) else {
                    Issue.record("\(name) was not refused: \(result)")
                    continue
                }
                #expect(count == 1)
                #expect(try await repo.head() == oldHead)
                #expect(try await repo.status() == before)
            }
            #expect(try await repo.tags("cafecito/before-rollback/*").isEmpty)
        }
    }

    @Test func `refuses during A merge conflict and during A merge in progress`() async throws {
        try await withRepository { repo in
            try await repo.commit("shared", "base\n")
            let checkpoint = try await repo.checkpoint("Base")
            try await repo.commit("shared", "main side\n")
            _ = try await repo.git.run(["switch", "-c", "other", checkpoint.refName], in: repo.folder)
            try await repo.commit("shared", "other side\n")
            _ = try await repo.git.run(["switch", "main"], in: repo.folder)
            let oldHead = try await repo.head()

            _ = try await repo.git.run(["merge", "other"], in: repo.folder, allowedStatuses: [0, 1])
            #expect(try await repo.status().contains("UU shared"))
            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .operationInProgress("merge"))
            #expect(try await repo.head() == oldHead)

            _ = try await repo.git.run(["merge", "--abort"], in: repo.folder)
            _ = try await repo.git.run(["switch", "-c", "clean-merge", checkpoint.refName], in: repo.folder)
            try await repo.commit("only-here")
            _ = try await repo.git.run(["merge", "--no-commit", "--no-ff", "other"], in: repo.folder, allowedStatuses: [0, 1])
            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .operationInProgress("merge"))
        }
    }

    @Test func `refuses A checkpoint that is not in this branch`() async throws {
        try await withRepository { repo in
            try await repo.commit("a")
            _ = try await repo.git.run(["switch", "-c", "side"], in: repo.folder)
            try await repo.commit("side-only")
            let checkpoint = try await repo.checkpoint("On side")
            _ = try await repo.git.run(["switch", "main"], in: repo.folder)
            try await repo.commit("main-only")

            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .notAncestor)
        }
    }

    @Test func `refuses A detached head`() async throws {
        try await withRepository { repo in
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)
            _ = try await repo.git.run(["switch", "--detach"], in: repo.folder)

            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .detachedHead)
            #expect(try await repo.head() == oldHead)
        }
    }

    @Test func `refuses an unborn head`() async throws {
        try await withRepository { repo in
            let phantom = Checkpoint(
                refName: "refs/tags/cafecito/checkpoint/x", label: "x", createdAt: moment,
                commit: String(repeating: "a", count: 40), branch: "main", origin: .cafecito,
            )
            #expect(await refusal(repo.rollback.assess(phantom, folder: repo.folder)) == .unbornHead)
        }
    }

    @Test func `rolling back to head does nothing`() async throws {
        try await withRepository { repo in
            try await repo.commit("a")
            let checkpoint = try await repo.checkpoint("Now")

            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .alreadyAtCheckpoint)
            #expect(try await repo.tags("cafecito/before-rollback/*").isEmpty)
        }
    }

    @Test func `refuses A checkpoint whose tag was deleted`() async throws {
        try await withRepository { repo in
            let (checkpoint, _) = try await twoCommitsAfterACheckpoint(repo)
            _ = try await repo.git.run(["tag", "-d", checkpoint.refName.replacingOccurrences(of: "refs/tags/", with: "")], in: repo.folder)

            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .checkpointMissing)
        }
    }

    @Test func `aborts without resetting when the safety tag cannot be created`() async throws {
        try await withRepository { repo in
            guard geteuid() != 0 else { return }
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)
            let plan = try await repo.rollback.assess(checkpoint, folder: repo.folder).get()
            let directory = repo.folder.appending(path: ".git/refs/tags/cafecito")
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path) }

            let result = await repo.rollback.rollBack(to: plan, checkpoint: checkpoint, folder: repo.folder)

            guard case let .failure(.safetyTagFailed(tag, _)) = result else {
                Issue.record("expected the safety tag to fail: \(result)")
                return
            }
            #expect(tag == plan.safetyTagName)
            #expect(try await repo.head() == oldHead)
            #expect(try await repo.status() == "")
            #expect(FileManager.default.fileExists(atPath: repo.folder.appending(path: "c").path))
        }
    }

    @Test func `aborts when the safety tag name was taken after the confirmation`() async throws {
        try await withRepository { repo in
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)
            let plan = try await repo.rollback.assess(checkpoint, folder: repo.folder).get()
            _ = try await repo.git.run(["tag", plan.safetyTagName, checkpoint.commit], in: repo.folder)

            let result = await repo.rollback.rollBack(to: plan, checkpoint: checkpoint, folder: repo.folder)

            guard case .failure(.safetyTagFailed) = result else {
                Issue.record("expected the safety tag to fail: \(result)")
                return
            }
            #expect(try await repo.head() == oldHead)
        }
    }

    @Test func `aborts when A file is edited between the dialog and the confirmation`() async throws {
        try await withRepository { repo in
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)
            let plan = try await repo.rollback.assess(checkpoint, folder: repo.folder).get()
            try repo.write("c", "precious edit\n")

            let result = await repo.rollback.rollBack(to: plan, checkpoint: checkpoint, folder: repo.folder)

            guard case .uncommittedChanges = refusal(result) else {
                Issue.record("expected a dirty refusal: \(result)")
                return
            }
            #expect(try repo.read("c") == "precious edit\n")
            #expect(try await repo.head() == oldHead)
            #expect(try await repo.tags("cafecito/before-rollback/*").isEmpty)
        }
    }

    @Test func `aborts when head moved between the dialog and the confirmation`() async throws {
        try await withRepository { repo in
            let (checkpoint, _) = try await twoCommitsAfterACheckpoint(repo)
            let plan = try await repo.rollback.assess(checkpoint, folder: repo.folder).get()
            try await repo.commit("d")
            let moved = try await repo.head()

            let result = await repo.rollback.rollBack(to: plan, checkpoint: checkpoint, folder: repo.folder)

            #expect(result == .failure(.stale))
            #expect(try await repo.head() == moved)
            #expect(try await repo.tags("cafecito/before-rollback/*").isEmpty)
        }
    }

    @Test func `reports A failed reset and verifies nothing changed`() async throws {
        try await withRepository { repo in
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)
            let plan = try await repo.rollback.assess(checkpoint, folder: repo.folder).get()
            try Data().write(to: repo.folder.appending(path: ".git/index.lock"))

            let result = await repo.rollback.rollBack(to: plan, checkpoint: checkpoint, folder: repo.folder)

            guard case let .failure(.resetFailed(message, aftermath, tag)) = result else {
                Issue.record("expected the reset to fail: \(result)")
                return
            }
            #expect(aftermath == .untouched)
            #expect(tag == plan.safetyTagName)
            #expect(message.contains("index.lock"))
            if case let .failure(error) = result {
                #expect(error.message.contains("Nothing was changed"))
                #expect(error.message.contains(tag))
            }
            #expect(try await repo.head() == oldHead)
            #expect(FileManager.default.fileExists(atPath: repo.folder.appending(path: "c").path))
            #expect(try await repo.tags("cafecito/before-rollback/*") == [plan.safetyTagName])
        }
    }

    @Test func `reports when the branch ref cannot be updated after the files moved`() async throws {
        try await withRepository { repo in
            let (checkpoint, oldHead) = try await twoCommitsAfterACheckpoint(repo)
            let plan = try await repo.rollback.assess(checkpoint, folder: repo.folder).get()
            try Data().write(to: repo.folder.appending(path: ".git/refs/heads/main.lock"))

            let result = await repo.rollback.rollBack(to: plan, checkpoint: checkpoint, folder: repo.folder)

            guard case let .failure(.resetFailed(_, aftermath, _)) = result else {
                Issue.record("expected the reset to fail: \(result)")
                return
            }
            #expect(try await repo.head() == oldHead)
            let clean = try await repo.status() == ""
            #expect(aftermath == (clean ? .untouched : .headKeptFilesChanged))
        }
    }

    @Test func `refuses while A sequencer or bisect is active`() async throws {
        try await withRepository { repo in
            let (checkpoint, _) = try await twoCommitsAfterACheckpoint(repo)
            try FileManager.default.createDirectory(at: repo.folder.appending(path: ".git/sequencer"), withIntermediateDirectories: true)
            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .operationInProgress("cherry-pick or revert sequence"))
            try FileManager.default.removeItem(at: repo.folder.appending(path: ".git/sequencer"))
            try Data().write(to: repo.folder.appending(path: ".git/BISECT_LOG"))
            #expect(await refusal(repo.rollback.assess(checkpoint, folder: repo.folder)) == .operationInProgress("bisect"))
        }
    }

    @Test func `two rollbacks in the same second get distinct safety tags`() async throws {
        try await withRepository { repo in
            let (first, _) = try await twoCommitsAfterACheckpoint(repo)
            let firstPlan = try await repo.rollback.assess(first, folder: repo.folder).get()
            _ = try await repo.rollback.rollBack(to: firstPlan, checkpoint: first, folder: repo.folder).get()
            try await repo.commit("d")
            let second = try await repo.checkpoint("Second")
            try await repo.commit("e")

            let secondPlan = try await repo.rollback.assess(second, folder: repo.folder).get()
            #expect(secondPlan.safetyTagName == firstPlan.safetyTagName + "-2")
        }
    }
}
