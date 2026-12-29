import CafecitoCore
import CafecitoData
import Darwin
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

/// Git prints real paths (/private/var/...), which URL.resolvingSymlinksInPath would shorten back to /var.
private func realPath(_ url: URL) -> URL {
    guard let resolved = url.path.withCString({ realpath($0, nil) }) else { return url }
    defer { free(resolved) }
    return URL(filePath: String(cString: resolved))
}

@Suite(.enabled(if: gitWorks(), "git is not installed"))
struct WorktreeServiceRealRepositoryTests {
    private struct Fixture {
        let root: URL
        let main: URL
        let git: GitService
        let runner: ProcessGitRunner
        let service: WorktreeService

        func path(_ name: String) -> String { root.appending(path: name).path }
    }

    private func withFleet(_ body: (Fixture) async throws -> Void) async throws {
        try await withTemporaryDirectory { temporary in
            let root = realPath(temporary)
            let runner = ProcessGitRunner(
                timeout: .seconds(20),
                environment: [
                    "HOME": root.path,
                    "GIT_CONFIG_GLOBAL": "/dev/null",
                    "GIT_CONFIG_NOSYSTEM": "1",
                ],
            )
            let git = GitService(runner: runner)
            let main = root.appending(path: "main")
            try FileManager.default.createDirectory(at: main, withIntermediateDirectories: true)
            for arguments in [
                ["init", "--template=", "-b", "main"],
                ["config", "user.name", "Test"],
                ["config", "user.email", "test@example.com"],
                ["config", "commit.gpgsign", "false"],
            ] {
                _ = try await git.run(arguments, in: main)
            }
            try Data("one\n".utf8).write(to: main.appending(path: "tracked.txt"))
            _ = try await git.run(["add", "."], in: main)
            _ = try await git.run(["commit", "-m", "First commit"], in: main)
            try await body(Fixture(root: root, main: main, git: git, runner: runner, service: WorktreeService(git: git, queue: RepositoryWriteQueue())))
        }
    }

    private func plan(
        _ fixture: Fixture, name: String, mode: WorktreeAddInput.Mode = .newBranch,
        branch: String? = nil, start: String = "",
    ) async throws -> WorktreeAddPlan {
        let input = WorktreeAddInput(mode: mode, branchName: branch ?? name, startPoint: start, destination: fixture.path(name))
        let facts = try await fixture.service.addFacts(input: input, folder: fixture.main).get()
        return WorktreeAddPlan(input: input, facts: facts)
    }

    private func add(_ fixture: Fixture, name: String) async throws -> FleetEntry {
        let plan = try await plan(fixture, name: name)
        let result = await fixture.service.add(plan: plan, folder: fixture.main)
        #expect(result.failure == nil)
        let trees = try await WorktreeLister(runner: fixture.runner).worktrees(inFolder: fixture.main)
        let tree = try #require(trees.first { $0.head == .branch(name) })
        return FleetEntry(worktree: tree, displayName: name, state: .loaded)
    }

    @Test func `add modes`() async throws {
        try await withFleet { fixture in
            let new = try await plan(fixture, name: "wörk tree ☕", branch: "topic")
            #expect(await fixture.service.add(plan: new, folder: fixture.main).failure == nil)
            #expect(FileManager.default.fileExists(atPath: fixture.path("wörk tree ☕")))
            _ = try await fixture.git.run(["branch", "existing"], in: fixture.main)
            let existing = try await plan(fixture, name: "existing", mode: .existingBranch)
            #expect(await fixture.service.add(plan: existing, folder: fixture.main).failure == nil)
            let detached = try await plan(fixture, name: "detached", mode: .detached, start: "HEAD")
            #expect(await fixture.service.add(plan: detached, folder: fixture.main).failure == nil)
            let trees = try await WorktreeLister(runner: fixture.runner).worktrees(inFolder: fixture.main)
            #expect(trees.contains { $0.head == .branch("topic") })
            #expect(trees.contains { $0.head == .branch("existing") })
            #expect(trees.contains { $0.head == .detached })
        }
    }

    @Test func `add refusals and empty directory`() async throws {
        try await withFleet { fixture in
            let folder = fixture.root.appending(path: "occupied")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            try Data("keep".utf8).write(to: folder.appending(path: "file"))
            let occupied = try await plan(fixture, name: "occupied")
            #expect(occupied.problems.contains(.destinationNonEmpty))
            #expect(await fixture.service.add(plan: occupied, folder: fixture.main).failure?.message.contains("non-empty") == true)
            try FileManager.default.removeItem(at: folder.appending(path: "file"))
            let empty = try await plan(fixture, name: "occupied")
            #expect(await fixture.service.add(plan: empty, folder: fixture.main).failure == nil)
            #expect(try await plan(fixture, name: "duplicate", branch: "occupied").problems.contains(.branchAlreadyExists("occupied")))
            #expect(try await plan(fixture, name: "duplicate", mode: .existingBranch, branch: "occupied").problems.contains(.branchCheckedOut("occupied")))
            #expect(try await plan(fixture, name: "bad", branch: "a..b").problems.contains(.invalidBranchName))
            #expect(try await plan(fixture, name: "bad", mode: .detached, start: "HEAD:tracked.txt").problems.contains(.invalidCommit))
            #expect(try await plan(fixture, name: "main/child", branch: "child").problems.contains(.insideWorktree))
            #expect(try await plan(fixture, name: "main/.git/child", branch: "child").problems.contains(.insideGitDirectory))
            let alias = fixture.root.appending(path: "alias")
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: fixture.main)
            #expect(try await plan(fixture, name: "alias", branch: "child").problems.contains(.existingWorktree))
            #expect(try await plan(fixture, name: "alias/child", branch: "child").problems.contains(.insideWorktree))
        }
    }

    @Test(arguments: ["clean", "tracked", "untracked"])
    func `remove and keep branch`(kind: String) async throws {
        try await withFleet { fixture in
            let entry = try await add(fixture, name: "topic")
            if kind != "clean" {
                let file = URL(filePath: entry.path).appending(path: kind == "tracked" ? "tracked.txt" : "new.txt")
                try Data("changed".utf8).write(to: file)
            }
            let plan = WorktreeRemovePlan(entry: entry, isWriteRunning: false)
            let snapshot = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            #expect(snapshot.dirty.changed == (kind == "clean" ? 0 : 1))
            #expect(snapshot.dirty.unstaged == (kind == "tracked" ? 1 : 0))
            #expect(snapshot.dirty.untracked == (kind == "untracked" ? 1 : 0))
            let confirmation = try plan.confirmation(for: snapshot).get()
            #expect(confirmation.level == (kind == "clean" ? .clean : .discard(changeCount: 1)))
            let outcome = await fixture.service.remove(plan: plan, typedName: "topic", shown: snapshot, folder: fixture.main)
            #expect(outcome.failure == nil)
            #expect(!FileManager.default.fileExists(atPath: entry.path))
            #expect(try await fixture.git.run(["rev-parse", "--verify", "refs/heads/topic"], in: fixture.main).status == 0)
        }
    }

    @Test func `stale and locked`() async throws {
        try await withFleet { fixture in
            let entry = try await add(fixture, name: "topic")
            let plan = WorktreeRemovePlan(entry: entry, isWriteRunning: false)
            let shown = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            let file = URL(filePath: entry.path).appending(path: "new.txt")
            try Data("new".utf8).write(to: file)
            let stale = await fixture.service.remove(plan: plan, typedName: "", shown: shown, folder: fixture.main)
            #expect(stale.failure?.message == WorktreeRemoveRefusal.stale.message)
            #expect(FileManager.default.fileExists(atPath: entry.path))
            try FileManager.default.removeItem(at: file)
            _ = try await fixture.git.run(["worktree", "lock", "--", entry.path], in: fixture.main)
            let trees = try await WorktreeLister(runner: fixture.runner).worktrees(inFolder: fixture.main)
            let lockedTree = try #require(trees.first { $0.path == entry.path })
            let lockedEntry = FleetEntry(worktree: lockedTree, displayName: "topic", state: .loaded)
            #expect(WorktreeRemovePlan(entry: lockedEntry, isWriteRunning: false).refusal == .isLocked(reason: nil))
            let locked = await fixture.service.remove(plan: plan, typedName: "", shown: shown, folder: fixture.main)
            #expect(locked.failure?.message.contains("locked worktree") == true)
            #expect(FileManager.default.fileExists(atPath: entry.path))
        }
    }

    @Test func `ignored files and typed name`() async throws {
        try await withFleet { fixture in
            let entry = try await add(fixture, name: "topic")
            try Data("*.env\n".utf8).write(to: URL(filePath: entry.path).appending(path: ".gitignore"))
            _ = try await fixture.git.run(["add", ".gitignore"], in: URL(filePath: entry.path))
            _ = try await fixture.git.run(["commit", "-m", "ignore env"], in: URL(filePath: entry.path))
            try Data("secret".utf8).write(to: URL(filePath: entry.path).appending(path: "a.env"))
            let plan = WorktreeRemovePlan(entry: entry, isWriteRunning: false)
            let shown = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            #expect(shown.ignored == ["a.env"])
            let confirmation = try plan.confirmation(for: shown).get()
            #expect(confirmation.level == .clean)
            #expect(confirmation.requiresTypedName)
            #expect(confirmation.message.contains("a.env"))
            let refused = await fixture.service.remove(plan: plan, typedName: "", shown: shown, folder: fixture.main)
            #expect(refused.failure?.message.contains("typed name") == true)
            #expect(FileManager.default.fileExists(atPath: entry.path))
        }
    }

    @Test func `editing an already changed file is stale`() async throws {
        try await withFleet { fixture in
            let entry = try await add(fixture, name: "topic")
            let file = URL(filePath: entry.path).appending(path: "tracked.txt")
            try Data("one".utf8).write(to: file)
            let plan = WorktreeRemovePlan(entry: entry, isWriteRunning: false)
            let shown = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            try Data("a much longer second edit".utf8).write(to: file)
            let outcome = await fixture.service.remove(plan: plan, typedName: "topic", shown: shown, folder: fixture.main)
            #expect(outcome.failure?.message == WorktreeRemoveRefusal.stale.message)
            #expect(FileManager.default.fileExists(atPath: entry.path))
        }
    }

    @Test func `edit inside untracked folder is stale`() async throws {
        try await withFleet { fixture in
            let entry = try await add(fixture, name: "topic")
            let folder = URL(filePath: entry.path).appending(path: "notes")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            try Data("one".utf8).write(to: folder.appending(path: "a.txt"))
            let plan = WorktreeRemovePlan(entry: entry, isWriteRunning: false)
            let shown = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            try Data("a much longer edit".utf8).write(to: folder.appending(path: "a.txt"))
            let outcome = await fixture.service.remove(plan: plan, typedName: "topic", shown: shown, folder: fixture.main)
            #expect(outcome.failure?.message == WorktreeRemoveRefusal.stale.message)
            #expect(FileManager.default.fileExists(atPath: entry.path))
        }
    }

    @Test func `detached commit on no branch needs typed name`() async throws {
        try await withFleet { fixture in
            let plan = try await plan(fixture, name: "loose", mode: .detached, start: "HEAD")
            #expect(await fixture.service.add(plan: plan, folder: fixture.main).failure == nil)
            let folder = URL(filePath: fixture.path("loose"))
            _ = try await fixture.git.run(["commit", "--allow-empty", "-m", "only here"], in: folder)
            let trees = try await WorktreeLister(runner: fixture.runner).worktrees(inFolder: fixture.main)
            let tree = try #require(trees.first { $0.head == .detached })
            let entry = FleetEntry(worktree: tree, displayName: "loose", state: .loaded)
            let shown = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            #expect(shown.unreachableHead != nil)
            let confirmation = try WorktreeRemovePlan(entry: entry, isWriteRunning: false).confirmation(for: shown).get()
            #expect(confirmation.requiresTypedName)
            #expect(!confirmation.message.contains("keeps the branch"))
        }
    }

    @Test func `head detached after the card was loaded is still warned about`() async throws {
        try await withFleet { fixture in
            let entry = try await add(fixture, name: "topic")
            let folder = URL(filePath: entry.path)
            _ = try await fixture.git.run(["checkout", "--detach"], in: folder)
            _ = try await fixture.git.run(["commit", "--allow-empty", "-m", "only here"], in: folder)
            let plan = WorktreeRemovePlan(entry: entry, isWriteRunning: false)
            let shown = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            #expect(shown.isDetached)
            #expect(shown.unreachableHead != nil)
            let confirmation = try plan.confirmation(for: shown).get()
            #expect(confirmation.requiresTypedName)
            #expect(!confirmation.message.contains("keeps the branch"))
            let refused = await fixture.service.remove(plan: plan, typedName: "", shown: shown, folder: fixture.main)
            #expect(refused.failure?.message.contains("typed name") == true)
            #expect(FileManager.default.fileExists(atPath: entry.path))
        }
    }

    @Test func `prune refuses A changed listing`() async throws {
        try await withFleet { fixture in
            let first = try await add(fixture, name: "first")
            let second = try await add(fixture, name: "second")
            try FileManager.default.removeItem(atPath: first.path)
            let shown = try await fixture.service.pruneListing(folder: fixture.main).get()
            try FileManager.default.removeItem(atPath: second.path)
            let result = await fixture.service.prune(confirmed: shown, folder: fixture.main)
            guard case let .failure(failure) = result else {
                Issue.record("Expected the changed listing to be refused")
                return
            }
            #expect(failure.message.contains("changed"))
            #expect(try await fixture.service.pruneListing(folder: fixture.main).get().kind != .nothing)
        }
    }

    @Test func `prune missing and locked`() async throws {
        try await withFleet { fixture in
            #expect(try await fixture.service.pruneListing(folder: fixture.main).get().kind == .nothing)
            let gone = try await add(fixture, name: "gone")
            let locked = try await add(fixture, name: "locked")
            _ = try await fixture.git.run(["worktree", "lock", "--", locked.path], in: fixture.main)
            try FileManager.default.removeItem(atPath: gone.path)
            try FileManager.default.removeItem(atPath: locked.path)
            let listing = try await fixture.service.pruneListing(folder: fixture.main).get()
            guard case let .items(items) = listing.kind else {
                Issue.record("Expected stale worktree")
                return
            }
            #expect(items.map(\.name) == ["worktrees/gone"])
            _ = try await fixture.service.prune(confirmed: listing, folder: fixture.main).get()
            let trees = try await WorktreeLister(runner: fixture.runner).worktrees(inFolder: fixture.main)
            #expect(!trees.contains { $0.path == gone.path })
            #expect(trees.contains { $0.path == locked.path })
            #expect(try await fixture.service.pruneListing(folder: fixture.main).get().kind == .nothing)
        }
    }

    @Test func `card refusals and git error`() async throws {
        try await withFleet { fixture in
            let entry = try await add(fixture, name: "topic")
            let snapshot = try await fixture.service.prepareRemove(entry: entry, folder: fixture.main).get()
            let main = FleetEntry(worktree: .init(path: fixture.main.path, head: .branch("main")), displayName: "main", isMain: true, state: .loaded)
            let mainPlan = WorktreeRemovePlan(entry: main, isWriteRunning: false)
            #expect(await fixture.service.remove(plan: mainPlan, typedName: "", shown: snapshot, folder: fixture.main).failure?.message == WorktreeRemoveRefusal.isMain.message)
            var open = entry
            open.tabs = [.init(id: UUID(), title: "Terminal", directory: entry.path)]
            let openPlan = WorktreeRemovePlan(entry: open, isWriteRunning: false)
            #expect(openPlan.refusal == .hasOpenTabs(titles: ["Terminal"]))
            #expect(await fixture.service.remove(plan: openPlan, typedName: "", shown: snapshot, folder: fixture.main).failure != nil)

            // A branch created after validation still makes Git refuse the write.
            let runner = CreateBranchOnAddRunner(runner: fixture.runner)
            let service = WorktreeService(git: GitService(runner: runner), queue: RepositoryWriteQueue())
            let plan = try await plan(fixture, name: "race")
            let result = await service.add(plan: plan, folder: fixture.main)
            #expect(result.failure?.message.contains("already exists") == true)
            #expect(!FileManager.default.fileExists(atPath: fixture.path("race")))
        }
    }

    @Test func `parallel adds`() async throws {
        try await withFleet { fixture in
            let first = try await plan(fixture, name: "first")
            let second = try await plan(fixture, name: "second")
            async let a = fixture.service.add(plan: first, folder: fixture.main)
            async let b = fixture.service.add(plan: second, folder: fixture.main)
            let outcomes = await [a, b]
            #expect(outcomes.allSatisfy { $0.failure == nil })
            let trees = try await WorktreeLister(runner: fixture.runner).worktrees(inFolder: fixture.main)
            #expect(Set(trees.map(\.headLabelForTest)) == ["main", "first", "second"])
        }
    }
}

private extension Worktree {
    var headLabelForTest: String {
        if case let .branch(name) = head { return name }
        return ""
    }
}

private struct CreateBranchOnAddRunner: GitRunner {
    let runner: ProcessGitRunner

    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        if arguments.contains("worktree"), arguments.contains("add"), arguments.contains("-b") {
            _ = try await runner.run(["branch", "race"], in: folder)
        }
        return try await runner.run(arguments, in: folder)
    }
}
