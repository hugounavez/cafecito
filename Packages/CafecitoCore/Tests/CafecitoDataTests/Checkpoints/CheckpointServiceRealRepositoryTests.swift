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
struct CheckpointServiceRealRepositoryTests {
    private let moment = Date(timeIntervalSince1970: 1_700_000_000)

    private func commit(_ name: String, in folder: URL, _ git: GitService) async throws {
        try Data("\(name)\n".utf8).write(to: folder.appending(path: name))
        _ = try await git.run(["add", "--", name], in: folder)
        _ = try await git.run(["commit", "-m", name], in: folder)
    }

    private func tags(in folder: URL, _ git: GitService) async throws -> [String] {
        try await git.run(["tag", "--list"], in: folder).standardOutput.split(separator: "\n").map(String.init)
    }

    @Test func `creates an annotated tag on HEAD with a label and trailers`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            let created = try await service.create(label: "Before the agent", folder: folder).get()

            #expect(created.refName == "refs/tags/cafecito/checkpoint/20231114-221320-before-the-agent")
            #expect(created.label == "Before the agent")
            #expect(created.branch == "main")
            #expect(created.origin == .cafecito)
            let type = try await git.run(["cat-file", "-t", created.refName], in: folder).standardOutput
            #expect(type == "tag\n")
            let head = try await git.run(["rev-parse", "HEAD"], in: folder).standardOutput.trimmingCharacters(in: .newlines)
            #expect(created.commit == head)
            let body = try await git.run(["tag", "-l", "--format=%(contents)", "cafecito/checkpoint/*"], in: folder).standardOutput
            #expect(body.contains("Cafecito-Checkpoint: 1"))
        }
    }

    @Test func `lists newest first by name timestamp with reach information`() async throws {
        try await withRepository { folder, git, _ in
            try await commit("a", in: folder, git)
            let first = CheckpointService(git: git, time: FixedTime(date: moment))
            let second = CheckpointService(git: git, time: FixedTime(date: moment.addingTimeInterval(60)))
            _ = try await first.create(label: "one", folder: folder).get()
            try await commit("b", in: folder, git)
            _ = try await second.create(label: "two", folder: folder).get()
            try await commit("c", in: folder, git)

            let list = try await first.list(folder: folder).get()

            #expect(list.checkpoints.map(\.label) == ["two", "one"])
            #expect(list.checkpoints.map(\.commitsAhead) == [1, 2])
            #expect(list.checkpoints.allSatisfy { $0.isAncestorOfHead })
        }
    }

    @Test func `a checkpoint on a commit no longer in the history is not an ancestor`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            _ = try await git.run(["checkout", "-q", "-b", "side"], in: folder)
            try await commit("b", in: folder, git)
            _ = try await service.create(label: "on side", folder: folder).get()
            _ = try await git.run(["checkout", "-q", "main"], in: folder)

            let list = try await service.list(folder: folder).get()

            #expect(list.checkpoints.first?.isAncestorOfHead == false)
            #expect(list.checkpoints.first?.commitsAhead == nil)
            #expect(list.checkpoints.first?.branch == "side")
        }
    }

    @Test func `labels with unicode and newlines are normalized and stored`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            let created = try await service.create(label: "  Café\nnaïve\t日本語 \u{1f}\u{1e} ", folder: folder).get()

            #expect(created.label == "Café naïve 日本語")
            #expect(created.refName.hasSuffix("-cafe-naive"))
            let listed = try await service.list(folder: folder).get()
            #expect(listed.checkpoints.map(\.label) == ["Café naïve 日本語"])
        }
    }

    @Test func `a label with no ASCII letters gets a plain timestamp name and an empty label the default`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            let unicode = try await service.create(label: "日本語", folder: folder).get()
            let empty = try await service.create(label: "   ", folder: folder).get()

            #expect(unicode.refName == "refs/tags/cafecito/checkpoint/20231114-221320")
            #expect(unicode.label == "日本語")
            #expect(empty.label == "Checkpoint")
            #expect(empty.refName == "refs/tags/cafecito/checkpoint/20231114-221320-checkpoint")
        }
    }

    @Test func `the same name in the same second gets a suffix`() async throws {
        try await withRepository { folder, git, _ in
            try await commit("a", in: folder, git)
            let service = CheckpointService(git: git, time: FixedTime(date: moment))
            let first = try await service.create(label: "same", folder: folder).get()
            let second = try await service.create(label: "same", folder: folder).get()
            let third = try await service.create(label: "same", folder: folder).get()

            #expect(second.refName == first.refName + "-2")
            #expect(third.refName == first.refName + "-3")
        }
    }

    @Test func `works on a detached HEAD`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            try await commit("b", in: folder, git)
            _ = try await git.run(["checkout", "-q", "--detach", "HEAD~1"], in: folder)

            let created = try await service.create(label: "detached", folder: folder).get()

            #expect(created.branch == nil)
            #expect(created.origin == .cafecito)
            let listed = try await service.list(folder: folder).get()
            #expect(listed.checkpoints.first?.branch == nil)
        }
    }

    @Test func `refuses before the first commit but lists nothing`() async throws {
        try await withRepository { folder, _, service in
            let result = await service.create(label: "x", folder: folder)

            #expect(result.failureValue == .unbornHead)
            #expect(CheckpointError.unbornHead.message == "Make a first commit before creating a checkpoint.")
            let listed = try await service.list(folder: folder).get()
            #expect(listed.checkpoints.isEmpty)
        }
    }

    @Test func `refuses while a merge is in progress`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            _ = try await git.run(["checkout", "-q", "-b", "other"], in: folder)
            try await commit("b", in: folder, git)
            _ = try await git.run(["checkout", "-q", "main"], in: folder)
            try await commit("c", in: folder, git)
            _ = try await git.run(["merge", "--no-commit", "--no-ff", "other"], in: folder)

            let result = await service.create(label: "x", folder: folder)

            #expect(result.failureValue == .operationInProgress("merge"))
            let remaining = try await tags(in: folder, git)
            #expect(remaining.isEmpty)
        }
    }

    @Test func `refuses while a rebase is stopped on a conflict`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            _ = try await git.run(["checkout", "-q", "-b", "other"], in: folder)
            try Data("other\n".utf8).write(to: folder.appending(path: "a"))
            _ = try await git.run(["commit", "-qam", "other"], in: folder)
            _ = try await git.run(["checkout", "-q", "main"], in: folder)
            try Data("main\n".utf8).write(to: folder.appending(path: "a"))
            _ = try await git.run(["commit", "-qam", "main"], in: folder)
            _ = try await git.run(["checkout", "-q", "other"], in: folder)
            _ = try await git.run(["rebase", "main"], in: folder, allowedStatuses: [1])

            let result = await service.create(label: "x", folder: folder)

            #expect(result.failureValue == .operationInProgress("rebase"))
        }
    }

    @Test func `reports a folder that is not a repository`() async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: isolated(folder)))
            let service = CheckpointService(git: git)
            guard case .failure(.notARepository) = await service.create(label: "x", folder: folder) else {
                Issue.record("expected notARepository")
                return
            }
            guard case .failure(.notARepository) = await service.list(folder: folder) else {
                Issue.record("expected notARepository")
                return
            }
        }
    }

    @Test func `refuses a bare repository`() async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: isolated(folder)))
            _ = try await git.run(["init", "--bare", "--template=", "-b", "main"], in: folder)

            let result = await CheckpointService(git: git).create(label: "x", folder: folder)

            #expect(result.failureValue == .bareRepository)
        }
    }

    @Test func `shows git's identity error and a fix when no identity is configured`() async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: isolated(folder)))
            _ = try await git.run(["init", "--template=", "-b", "main"], in: folder)
            _ = try await git.run(["config", "user.useConfigOnly", "true"], in: folder)
            _ = try await git.run(["config", "commit.gpgsign", "false"], in: folder)
            try Data("a\n".utf8).write(to: folder.appending(path: "a"))
            _ = try await git.run(["add", "a"], in: folder)
            _ = try await git.run(["-c", "user.name=T", "-c", "user.email=t@example.com", "commit", "-m", "a"], in: folder)

            let result = await CheckpointService(git: git).create(label: "x", folder: folder)

            guard case let .failure(.identityMissing(message)) = result else {
                Issue.record("expected identityMissing, got \(result)")
                return
            }
            #expect(!message.isEmpty)
            #expect(result.failureValue?.message.contains("git config user.name") == true)
            let remaining = try await tags(in: folder, git)
            #expect(remaining.isEmpty)
        }
    }

    @Test func `user tags are never listed or changed`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            _ = try await git.run(["tag", "v1.0"], in: folder)
            _ = try await git.run(["tag", "-a", "release", "-m", "Release"], in: folder)
            _ = try await git.run(["tag", "cafecito/checkpointer"], in: folder)
            _ = try await git.run(["tag", "cafecito/checkpoint-old"], in: folder)
            let before = try await git.run(["for-each-ref", "refs/tags", "--format=%(refname) %(objectname)"], in: folder).standardOutput

            _ = try await service.create(label: "mine", folder: folder).get()
            let list = try await service.list(folder: folder).get()

            #expect(list.checkpoints.count == 1)
            let after = try await git.run(["for-each-ref", "refs/tags", "--format=%(refname) %(objectname)"], in: folder).standardOutput
            for line in before.split(separator: "\n") { #expect(after.contains(line)) }
        }
    }

    @Test func `a foreign annotated tag and a lightweight tag under the prefix are listed with notes`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            _ = try await git.run(["tag", "-a", "cafecito/checkpoint/handmade", "-m", "Hand made"], in: folder)
            _ = try await git.run(["tag", "cafecito/checkpoint/light"], in: folder)

            let list = try await service.list(folder: folder).get()

            #expect(list.checkpoints.count == 2)
            #expect(list.checkpoints.allSatisfy { $0.note != nil })
            #expect(list.checkpoints.contains { $0.label == "Hand made" })
            #expect(list.checkpoints.allSatisfy { $0.isAncestorOfHead })
        }
    }

    @Test func `many tags are capped and only checkpoints are read`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            let head = try await git.run(["rev-parse", "HEAD"], in: folder).standardOutput
            for (prefix, count) in [("cafecito/checkpoint/n", 250), ("user/t", 300)] {
                for index in 0..<count {
                    let file = folder.appending(path: ".git/refs/tags/\(prefix)\(String(format: "%04d", index))")
                    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try Data(head.utf8).write(to: file)
                }
            }

            let list = try await service.list(folder: folder).get()

            #expect(list.checkpoints.count == CheckpointList.limit)
            #expect(list.hasMore)
            #expect(list.checkpoints.filter { $0.commitsAhead != nil }.count == CheckpointList.reachLimit)
        }
    }

    @Test func `a tag named like the branch does not change the stored branch name`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            _ = try await git.run(["tag", "main"], in: folder)

            let created = try await service.create(label: "x", folder: folder).get()

            #expect(created.branch == "main")
        }
    }

    @Test func `a configured tag signing setting does not apply`() async throws {
        try await withRepository { folder, git, service in
            try await commit("a", in: folder, git)
            _ = try await git.run(["config", "tag.forceSignAnnotated", "true"], in: folder)
            _ = try await git.run(["config", "gpg.program", "/usr/bin/false"], in: folder)

            let created = try await service.create(label: "x", folder: folder).get()

            #expect(created.origin == .cafecito)
        }
    }

    private func isolated(_ folder: URL) -> [String: String] {
        [
            "HOME": folder.path, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_TRACE": "0", "GIT_TRACE2": "0",
        ]
    }

    private func withRepository(_ body: (URL, GitService, CheckpointService) async throws -> Void) async throws {
        try await withTemporaryDirectory { folder in
            let git = GitService(runner: ProcessGitRunner(timeout: .seconds(20), environment: isolated(folder)))
            _ = try await git.run(["init", "--template=", "-b", "main"], in: folder)
            _ = try await git.run(["config", "user.name", "Test"], in: folder)
            _ = try await git.run(["config", "user.email", "test@example.com"], in: folder)
            _ = try await git.run(["config", "commit.gpgsign", "false"], in: folder)
            _ = try await git.run(["config", "tag.gpgsign", "false"], in: folder)
            try await body(folder, git, CheckpointService(git: git, time: FixedTime(date: moment)))
        }
    }
}

private extension Result {
    var failureValue: Failure? {
        if case let .failure(error) = self { error } else { nil }
    }
}
