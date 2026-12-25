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

@Suite(.enabled(if: gitWorks(), "git is not installed"))
struct ConflictReaderRealRepositoryTests {

    private func commit(_ content: Data?, path: String, in folder: URL, git: GitService) async throws {
        let file = folder.appending(path: path)
        if let content {
            try content.write(to: file)
        } else if FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        _ = try await git.run(["add", "-A"], in: folder)
        _ = try await git.run(["commit", "--allow-empty", "-m", "Change"], in: folder)
    }

    private func prepare(base: Data?, ours: Data?, theirs: Data?, path: String, folder: URL, git: GitService) async throws {
        try await commit(base, path: path, in: folder, git: git)
        _ = try await git.run(["checkout", "-b", "feature"], in: folder)
        try await commit(theirs, path: path, in: folder, git: git)
        _ = try await git.run(["checkout", "main"], in: folder)
        try await commit(ours, path: path, in: folder, git: git)
    }

    private func text(_ value: String) -> ConflictContent {
        ConflictContentClassifier.classify(Data(value.utf8))
    }

    @Test func `reads merge stages for unusual path and preserves index and status`() async throws {
        try await withRepository { folder, git in
            let path = "a café\nfile"
            try await prepare(base: Data("base\n".utf8), ours: Data("ours\n".utf8), theirs: Data("theirs\n".utf8),
                              path: path, folder: folder, git: git)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [0, 1])
            let index = folder.appending(path: ".git/index")
            let before = try Data(contentsOf: index)
            let status = try await git.run(["status", "--porcelain=v1", "-z"], in: folder)
            let versions = try await ConflictReader(git: git).read(path: GitPath(path), kind: .bothModified, in: folder)
            #expect(versions.base.content == text("base\n"))
            #expect(versions.ours.content == text("ours\n"))
            #expect(versions.theirs.content == text("theirs\n"))
            #expect(versions.sides.theirs == "feature (incoming)")
            #expect(versions.sides.ours == "main (current)")
            if case .text(let markers, _) = versions.workingTree {
                #expect(markers.contains("<<<<<<<"))
            } else { Issue.record("Expected conflict markers") }
            #expect(try Data(contentsOf: index) == before)
            #expect(try await git.run(["status", "--porcelain=v1", "-z"], in: folder) == status)
            let file = folder.appending(path: path)
            try FileManager.default.removeItem(at: file)
            try FileManager.default.createSymbolicLink(atPath: file.path, withDestinationPath: "/etc/passwd")
            let symlink = try await ConflictReader(git: git).read(path: GitPath(path), kind: .bothModified, in: folder)
            #expect(symlink.workingTree == .symlink(target: "/etc/passwd"))
        }
    }

    @Test(arguments: [ConflictKind.bothAdded, .deletedByUs, .deletedByThem])
    func `represents missing stages`(kind: ConflictKind) async throws {
        try await withRepository { folder, git in
            try await prepare(base: kind == .bothAdded ? nil : Data("base".utf8),
                              ours: kind == .deletedByUs ? nil : Data("ours".utf8),
                              theirs: kind == .deletedByThem ? nil : Data("theirs".utf8),
                              path: "file", folder: folder, git: git)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [0, 1])
            let versions = try await ConflictReader(git: git).read(path: GitPath("file"), kind: kind, in: folder)
            #expect((versions.base == .absent) == (kind == .bothAdded))
            #expect((versions.ours == .absent) == (kind == .deletedByUs))
            #expect((versions.theirs == .absent) == (kind == .deletedByThem))
        }
    }

    @Test func `classifies binary and oversized conflicts`() async throws {
        try await withRepository { folder, git in
            try await prepare(base: Data([0, 1]), ours: Data([0, 2]), theirs: Data([0, 3]),
                              path: "file", folder: folder, git: git)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [0, 1])
            let binary = try await ConflictReader(git: git).read(path: GitPath("file"), kind: .bothModified, in: folder)
            #expect(binary.ours.content == .binary(size: 2))
            let large = try await ConflictReader(git: git, versionLimit: 1).read(path: GitPath("file"), kind: .bothModified, in: folder)
            #expect(large.ours.content == .tooLarge(size: 2))
            #expect(large.workingTree == .tooLarge(size: 2))
        }
    }

    @Test func `labels a rebase and preserves upstream stage two`() async throws {
        try await withRepository { folder, git in
            try await prepare(base: Data("base".utf8), ours: Data("upstream".utf8), theirs: Data("feature".utf8),
                              path: "file", folder: folder, git: git)
            _ = try await git.run(["checkout", "feature"], in: folder)
            _ = try await git.run(["rebase", "main"], in: folder, allowedStatuses: [0, 1])
            let versions = try await ConflictReader(git: git).read(path: GitPath("file"), kind: .bothModified, in: folder)
            #expect(versions.sides.swapped)
            #expect(versions.sides.ours == "main (upstream)")
            #expect(versions.sides.theirs == "feature (your commit)")
            #expect(versions.ours.content == text("upstream"))
        }
    }

    @Test func `labels cherry pick in a linked worktree`() async throws {
        try await withRepository { folder, git in
            try await prepare(base: Data("base".utf8), ours: Data("ours".utf8), theirs: Data("theirs".utf8),
                              path: "file", folder: folder, git: git)
            let sha = try await git.run(["rev-parse", "--short=7", "feature"], in: folder).standardOutput.trimmingCharacters(in: .newlines)
            let linked = folder.appending(path: "linked")
            _ = try await git.run(["worktree", "add", "-b", "linked", linked.path, "main"], in: folder)
            _ = try await git.run(["cherry-pick", "feature"], in: linked, allowedStatuses: [0, 1])
            let versions = try await ConflictReader(git: git).read(path: GitPath("file"), kind: .bothModified, in: linked)
            #expect(versions.sides.theirs == "Cherry-picked \(sha)")
            #expect(!versions.sides.swapped)
        }
    }

    @Test func `reports a clean path as not conflicted`() async throws {
        try await withRepository { folder, git in
            try await commit(Data("clean".utf8), path: "file", in: folder, git: git)
            await #expect(throws: ConflictError.notConflicted(path: "file")) {
                try await ConflictReader(git: git).read(path: GitPath("file"), kind: .bothModified, in: folder)
            }
        }
    }

    @Test func `surfaces executable mode changes in a conflict`() async throws {
        try await withRepository { folder, git in
            try await prepare(base: Data("base".utf8), ours: Data("ours".utf8), theirs: Data("theirs".utf8),
                              path: "file", folder: folder, git: git)
            _ = try await git.run(["update-index", "--chmod=+x", "file"], in: folder)
            _ = try await git.run(["commit", "-m", "Executable"], in: folder)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.appending(path: "file").path)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [0, 1])
            let versions = try await ConflictReader(git: git).read(path: GitPath("file"), kind: .bothModified, in: folder)
            #expect(versions.modesDiffer)
            #expect(versions.ours.isExecutable)
        }
    }

    @Test func `reads rename delete conflict at the renamed path`() async throws {
        try await withRepository { folder, git in
            try await commit(Data("base".utf8), path: "old", in: folder, git: git)
            _ = try await git.run(["checkout", "-b", "feature"], in: folder)
            _ = try await git.run(["mv", "old", "new"], in: folder)
            _ = try await git.run(["commit", "-m", "Rename"], in: folder)
            _ = try await git.run(["checkout", "main"], in: folder)
            try await commit(nil, path: "old", in: folder, git: git)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [0, 1])
            let versions = try await ConflictReader(git: git).read(path: GitPath("new"), kind: .deletedByUs, in: folder)
            #expect(versions.base.content == text("base"))
            #expect(versions.ours == .absent)
            #expect(versions.theirs.content == text("base"))
        }
    }

    @Test func `reads nested working file and handles deletion and directory replacement`() async throws {
        try await withRepository { folder, git in
            let path = "dir/file"
            try FileManager.default.createDirectory(at: folder.appending(path: "dir"), withIntermediateDirectories: false)
            try await prepare(base: Data("base\n".utf8), ours: Data("ours\n".utf8), theirs: Data("theirs\n".utf8),
                              path: path, folder: folder, git: git)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [1])
            let reader = ConflictReader(git: git)
            let file = folder.appending(path: path)
            let markers = try Data(contentsOf: file)
            let versions = try await reader.read(path: GitPath(path), kind: .bothModified, in: folder)
            #expect(versions.workingTree == text(String(decoding: markers, as: UTF8.self)))
            #expect(String(decoding: markers, as: UTF8.self).contains("<<<<<<<"))
            try FileManager.default.removeItem(at: file)
            let deleted = try await reader.read(path: GitPath(path), kind: .bothModified, in: folder)
            #expect(deleted.workingTree == .absent)
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            let directory = try await reader.read(path: GitPath(path), kind: .bothModified, in: folder)
            #expect(directory.workingTree == .unreadable("a folder (or submodule)"))
            try FileManager.default.removeItem(at: folder.appending(path: "dir"))
            try Data("plain".utf8).write(to: folder.appending(path: "dir"))
            let parentIsFile = try await reader.read(path: GitPath(path), kind: .bothModified, in: folder)
            #expect(parentIsFile.workingTree == .absent)
        }
    }

    @Test func `labels stash pop conflicts`() async throws {
        try await withRepository { folder, git in
            try await commit(Data("base\n".utf8), path: "file", in: folder, git: git)
            try Data("stashed\n".utf8).write(to: folder.appending(path: "file"))
            _ = try await git.run(["stash", "push"], in: folder)
            try await commit(Data("current\n".utf8), path: "file", in: folder, git: git)
            _ = try await git.run(["stash", "pop"], in: folder, allowedStatuses: [1])
            let versions = try await ConflictReader(git: git).read(path: GitPath("file"), kind: .bothModified, in: folder)
            #expect(versions.sides.ours == "Current changes")
            #expect(versions.sides.theirs == "Stashed changes")
            #expect(versions.ours.content == text("current\n"))
            #expect(versions.theirs.content == text("stashed\n"))
        }
    }

    @Test func `labels revert conflicts`() async throws {
        try await withRepository { folder, git in
            try await commit(Data("base\n".utf8), path: "file", in: folder, git: git)
            try await commit(Data("change\n".utf8), path: "file", in: folder, git: git)
            let sha = try await git.run(["rev-parse", "HEAD"], in: folder).standardOutput.trimmingCharacters(in: .newlines)
            try await commit(Data("current\n".utf8), path: "file", in: folder, git: git)
            _ = try await git.run(["revert", "--no-edit", sha], in: folder, allowedStatuses: [1])
            let versions = try await ConflictReader(git: git).read(path: GitPath("file"), kind: .bothModified, in: folder)
            #expect(versions.sides.theirs == "Reverting \(sha.prefix(7))")
            #expect(versions.ours.content == text("current\n"))
            #expect(versions.theirs.content == text("base\n"))
        }
    }

    @Test func `does not read a working tree file behind a symlinked folder`() async throws {
        try await withRepository { folder, git in
            try FileManager.default.createDirectory(at: folder.appending(path: "dir"), withIntermediateDirectories: false)
            try await prepare(base: Data("base\n".utf8), ours: Data("ours\n".utf8), theirs: Data("theirs\n".utf8),
                              path: "dir/file", folder: folder, git: git)
            _ = try await git.run(["merge", "feature"], in: folder, allowedStatuses: [0, 1])
            let outside = folder.deletingLastPathComponent().appending(path: "outside-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: outside) }
            try Data("secret\n".utf8).write(to: outside.appending(path: "file"))
            try FileManager.default.removeItem(at: folder.appending(path: "dir"))
            try FileManager.default.createSymbolicLink(atPath: folder.appending(path: "dir").path, withDestinationPath: outside.path)
            let versions = try await ConflictReader(git: git).read(path: GitPath("dir/file"), kind: .bothModified, in: folder)
            #expect(versions.workingTree == .unreadable("outside the repository"))
            #expect(versions.ours.content == text("ours\n"))
        }
    }

    private func isolatedEnvironment(in folder: URL) -> [String: String] {
        [
            "HOME": folder.path,
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_TRACE": "0",
            "GIT_TRACE2": "0",
        ]
    }

    private func withRepository(_ body: (URL, GitService) async throws -> Void) async throws {
        try await withTemporaryDirectory { folder in
            let runner = ProcessGitRunner(timeout: .seconds(20), environment: isolatedEnvironment(in: folder))
            let service = GitService(runner: runner)
            _ = try await service.run(["init", "--template=", "-b", "main"], in: folder)
            _ = try await service.run(["config", "user.name", "Test"], in: folder)
            _ = try await service.run(["config", "user.email", "test@example.com"], in: folder)
            _ = try await service.run(["config", "commit.gpgsign", "false"], in: folder)
            _ = try await service.run(["config", "merge.conflictstyle", "merge"], in: folder)
            try await body(folder, service)
        }
    }
}
