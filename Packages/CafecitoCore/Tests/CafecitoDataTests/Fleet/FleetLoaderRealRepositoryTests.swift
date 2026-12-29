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
    URL(filePath: url.path.withCString { realpath($0, nil).map { String(cString: $0) } } ?? url.path)
}

@Suite(.enabled(if: gitWorks(), "git is not installed"))
struct FleetLoaderRealRepositoryTests {
    private struct Fixture {
        let root: URL
        let main: URL
        let git: GitService
        let runner: ProcessGitRunner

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
            try await body(Fixture(root: root, main: main, git: git, runner: runner))
        }
    }

    private func updates(_ fixture: Fixture, tabs: [FleetTab] = [], current: String? = nil) async -> [String: FleetEntry] {
        var entries: [String: FleetEntry] = [:]
        for await update in FleetLoader(runner: fixture.runner).updates(folder: fixture.main, tabs: tabs, currentFolder: current) {
            switch update {
            case let .listed(listed, _): for entry in listed { entries[entry.path] = entry }
            case let .entry(entry): entries[entry.path] = entry
            case .listFailed: break
            }
        }
        return entries
    }

    @Test func `a repository with one worktree is a fleet of one`() async throws {
        try await withFleet { fixture in
            let entries = await updates(fixture)

            #expect(entries.count == 1)
            let main = entries[fixture.main.path]
            #expect(main?.state == .loaded)
            #expect(main?.isMain == true)
            #expect(main?.headLabel == "main")
            #expect(main?.dirty?.isClean == true)
            #expect(main?.tracking == nil)
            #expect(main?.lastCommit?.subject == "First commit")
        }
    }

    @Test func `reads dirty detached locked missing and broken worktrees side by side`() async throws {
        try await withFleet { fixture in
            let git = fixture.git
            for arguments in [
                ["worktree", "add", "-b", "dirty", "../dirty"],
                ["worktree", "add", "--detach", "../detached"],
                ["worktree", "add", "-b", "locked", "../locked"],
                ["worktree", "lock", "--reason", "on a usb drive", "../locked"],
                ["worktree", "add", "-b", "gone", "../gone"],
                ["worktree", "add", "-b", "broken", "../broken"],
            ] {
                _ = try await git.run(arguments, in: fixture.main)
            }
            let dirty = fixture.root.appending(path: "dirty")
            try Data("two\n".utf8).write(to: dirty.appending(path: "staged.txt"))
            _ = try await git.run(["add", "staged.txt"], in: dirty)
            try Data("changed\n".utf8).write(to: dirty.appending(path: "tracked.txt"))
            try Data("new\n".utf8).write(to: dirty.appending(path: "untracked.txt"))
            try FileManager.default.removeItem(at: fixture.root.appending(path: "gone"))
            try Data("garbage\n".utf8).write(to: fixture.main.appending(path: ".git/worktrees/broken/HEAD"))

            try FileManager.default.createDirectory(at: dirty.appending(path: "sub"), withIntermediateDirectories: true)
            let tab = FleetTab(id: UUID(), title: "dirty", directory: dirty.appending(path: "sub").path, agent: .working)
            let entries = await updates(fixture, tabs: [tab], current: dirty.path)

            #expect(entries.count == 6)
            #expect(entries[fixture.main.path]?.isMain == true)
            #expect(entries[fixture.main.path]?.dirty?.isClean == true)

            let dirtyEntry = entries[dirty.path]
            #expect(dirtyEntry?.headLabel == "dirty")
            #expect(dirtyEntry?.dirty == DirtyCounts(staged: 1, unstaged: 1, untracked: 1, changed: 3))
            #expect(dirtyEntry?.isCurrent == true)
            #expect(dirtyEntry?.tabs == [tab])

            let detached = entries[fixture.path("detached")]
            #expect(detached?.headLabel.hasPrefix("detached at ") == true)
            #expect(detached?.state == .loaded)

            let locked = entries[fixture.path("locked")]
            #expect(locked?.worktree.isLocked == true)
            #expect(locked?.worktree.lockReason == "on a usb drive")
            #expect(locked?.state == .loaded)
            #expect(locked?.dirty?.isClean == true)

            let gone = entries[fixture.path("gone")]
            #expect(gone?.state == .missing)
            #expect(gone?.worktree.isPrunable == true)
            #expect(gone?.dirty == nil)

            guard case .failed? = entries[fixture.path("broken")]?.state else {
                Issue.record("the broken worktree should fail on its own")
                return
            }
        }
    }

    @Test func `a branch without commits loads with no last commit`() async throws {
        try await withTemporaryDirectory { temporary in
            let root = realPath(temporary)
            let runner = ProcessGitRunner(
                timeout: .seconds(20),
                environment: ["HOME": root.path, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"],
            )
            _ = try await GitService(runner: runner).run(["init", "--template=", "-b", "main"], in: root)
            var loaded: FleetEntry?
            for await update in FleetLoader(runner: runner).updates(folder: root) {
                if case let .entry(entry) = update { loaded = entry }
            }
            #expect(loaded?.state == .loaded)
            #expect(loaded?.lastCommit == nil)
        }
    }

    @Test func `a bare repository lists itself without status`() async throws {
        try await withTemporaryDirectory { temporary in
            let root = realPath(temporary)
            let runner = ProcessGitRunner(
                timeout: .seconds(20),
                environment: ["HOME": root.path, "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"],
            )
            let bare = root.appending(path: "bare.git")
            try FileManager.default.createDirectory(at: bare, withIntermediateDirectories: true)
            _ = try await GitService(runner: runner).run(["init", "--template=", "--bare", "-b", "main"], in: bare)

            var listed: [FleetEntry] = []
            for await update in FleetLoader(runner: runner).updates(folder: bare) {
                if case let .listed(entries, _) = update { listed = entries }
            }

            #expect(listed.count == 1)
            #expect(listed.first?.state == .loaded)
            #expect(listed.first?.headLabel == "bare")
            #expect(listed.first?.dirty == nil)
        }
    }
}
