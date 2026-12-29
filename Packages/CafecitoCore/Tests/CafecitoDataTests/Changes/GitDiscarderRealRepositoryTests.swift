import CafecitoCore
@testable import CafecitoData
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
struct GitDiscarderRealRepositoryTests {
    private func write(_ text: String, _ path: String, in folder: URL) throws {
        try Data(text.utf8).write(to: folder.appending(path: path))
    }

    private func rows(in folder: URL, service: GitService) async throws -> [ChangeRow] {
        let result = await ChangesLoader(git: service).load(folder: folder)
        guard case let .loaded(model) = result else {
            throw GitError.unexpectedOutput
        }
        return model.sections.flatMap(\.rows)
    }

    private func commitFile(_ path: String, in folder: URL, service: GitService) async throws {
        try write("original\n", path, in: folder)
        _ = try await service.run(["add", "--", path], in: folder)
        _ = try await service.run(["commit", "-m", "Initial"], in: folder)
    }

    private func status(in folder: URL, service: GitService) async throws -> String {
        try await service.run(["status", "--porcelain=v1", "-z"], in: folder).standardOutput
    }

    private func plan(_ section: ChangeSection, in folder: URL, service: GitService) async throws -> DiscardPlan {
        let state = await ChangesLoader(git: service).load(folder: folder)
        guard case let .loaded(model) = state else { throw GitError.unexpectedOutput }
        return try DiscardPlan.section(section, in: model).get()
    }

    private func discard(_ section: ChangeSection, in folder: URL, service: GitService) async throws -> DiscardOutcome {
        let plan = try await plan(section, in: folder, service: service)
        let discarder = GitDiscarder(git: service, queue: RepositoryWriteQueue())
        switch await discarder.prepare(plan, folder: folder) {
        case let .success(prepared): return await discarder.perform(prepared, folder: folder)
        case let .failure(refusal): return DiscardOutcome(discarded: [], notDiscarded: plan.rows.map(\.gitPath.display), refusal: refusal)
        }
    }

    @Test func `restores modified deleted and staged`() async throws {
        try await withRepository { folder, service in
            try await commitFile("file", in: folder, service: service)
            try write("modified", "file", in: folder)
            #expect(try await discard(.unstaged, in: folder, service: service).report == nil)
            #expect(try String(contentsOf: folder.appending(path: "file"), encoding: .utf8) == "original\n")
            try FileManager.default.removeItem(at: folder.appending(path: "file"))
            #expect(try await discard(.unstaged, in: folder, service: service).report == nil)
            #expect(try String(contentsOf: folder.appending(path: "file"), encoding: .utf8) == "original\n")
            try write("staged", "file", in: folder)
            _ = try await service.run(["add", "--", "file"], in: folder)
            try write("unstaged", "file", in: folder)
            #expect(try await discard(.unstaged, in: folder, service: service).report == nil)
            #expect(try String(contentsOf: folder.appending(path: "file"), encoding: .utf8) == "staged")
            #expect(try await service.run(["show", ":file"], in: folder).standardOutput == "staged")
            #expect(try await status(in: folder, service: service) == "M  file\0")
        }
    }

    @Test func `cleans literal names and directory`() async throws {
        try await withRepository { folder, service in
            for name in ["-x", "with space", "new\nline"] {
                try write("new", name, in: folder)
            }
            try FileManager.default.createDirectory(at: folder.appending(path: "dir"), withIntermediateDirectories: false)
            try write("new", "dir/file", in: folder)
            let outcome = try await discard(.untracked, in: folder, service: service)
            #expect(outcome.report == nil)
            #expect(Set(outcome.discarded) == ["-x", "with space", "new\nline", "dir/"])
            #expect(try await status(in: folder, service: service).isEmpty)
        }
    }

    @Test func `ignored files remain and partial progress is reported`() async throws {
        try await withRepository { folder, service in
            try FileManager.default.createDirectory(at: folder.appending(path: ".git/info"), withIntermediateDirectories: true)
            try write("*.ignored\n", ".git/info/exclude", in: folder)
            try write("keep", "top.ignored", in: folder)
            try write("delete", "file", in: folder)
            try FileManager.default.createDirectory(at: folder.appending(path: "dir"), withIntermediateDirectories: false)
            try write("keep", "dir/keep.ignored", in: folder)
            try write("delete", "dir/file", in: folder)
            let outcome = try await discard(.untracked, in: folder, service: service)
            #expect(outcome.discarded == ["file"])
            #expect(outcome.notDiscarded == ["dir/"])
            #expect(outcome.report?.contains("ignored files") == true)
            #expect(FileManager.default.fileExists(atPath: folder.appending(path: "top.ignored").path))
            #expect(FileManager.default.fileExists(atPath: folder.appending(path: "dir/keep.ignored").path))
            #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "dir/file").path))
        }
    }

    @Test func `symlink safety`() async throws {
        try await withRepository { folder, service in
            try await withTemporaryDirectory { outside in
                try write("outside", "file", in: outside)
                let link = folder.appending(path: "link")
                try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
                #expect(try await discard(.untracked, in: folder, service: service).report == nil)
                #expect(!FileManager.default.fileExists(atPath: link.path))
                try FileManager.default.createDirectory(at: link, withIntermediateDirectories: false)
                try await commitFile("link/file", in: folder, service: service)
                try FileManager.default.removeItem(at: link)
                try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
                let result = try await discard(.unstaged, in: folder, service: service)
                #expect(result.refusal == .unsafePath(GitPath("link/file")))
                #expect(try String(contentsOf: outside.appending(path: "file"), encoding: .utf8) == "outside")
            }
        }
    }

    @Test func `stale and index lock`() async throws {
        try await withRepository { folder, service in
            try await commitFile("file", in: folder, service: service)
            try write("modified", "file", in: folder)
            let rawPlan = try await plan(.unstaged, in: folder, service: service)
            let discarder = GitDiscarder(git: service, queue: RepositoryWriteQueue())
            let plan = try await discarder.prepare(rawPlan, folder: folder).get()
            try FileManager.default.removeItem(at: folder.appending(path: "file"))
            let stale = await GitDiscarder(git: service, queue: RepositoryWriteQueue()).perform(plan, folder: folder)
            #expect(stale.refusal == .stale)
            #expect(stale.report?.contains("The repository changed, refresh and try again") == true)
            #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "file").path))
            try write("modified", "file", in: folder)
            try write("", ".git/index.lock", in: folder)
            let locked = try await discard(.unstaged, in: folder, service: service)
            #expect(locked.failure?.isIndexLocked == true)
            #expect(locked.notDiscarded == ["file"])
            #expect(try String(contentsOf: folder.appending(path: "file"), encoding: .utf8) == "modified")
        }
    }

    @Test func `second chunk index lock reports partial progress`() async throws {
        try await withRepository { folder, service in
            let names = (0 ... 200).map { String(format: "file%03d", $0) }
            for name in names { try write("original", name, in: folder) }
            _ = try await service.run(["add", "--"] + names, in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            for name in names { try write("modified", name, in: folder) }
            let rawPlan = try await plan(.unstaged, in: folder, service: service)
            let discarder = GitDiscarder(git: service, queue: RepositoryWriteQueue())
            let plan = try await discarder.prepare(rawPlan, folder: folder).get()
            let runner = LockLastRestoreRunner(
                runner: ProcessGitRunner(timeout: .seconds(20), environment: isolatedEnvironment(in: folder)),
            )
            let result = await GitDiscarder(git: GitService(runner: runner), queue: RepositoryWriteQueue()).perform(plan, folder: folder)
            #expect(result.discarded == Array(names.prefix(200)))
            #expect(result.notDiscarded == ["file200"])
            #expect(result.failure?.isIndexLocked == true)
            #expect(result.report?.contains("file200") == true)
            #expect(result.report?.contains("index.lock") == true)
            #expect(try String(contentsOf: folder.appending(path: "file000"), encoding: .utf8) == "original")
            #expect(try String(contentsOf: folder.appending(path: "file200"), encoding: .utf8) == "modified")
        }
    }

    @Test func `read only tracked file`() async throws {
        try await withRepository { folder, service in
            try await commitFile("file", in: folder, service: service)
            try write("modified", "file", in: folder)
            let url = folder.appending(path: "file")
            try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: url.path)
            let result = try await discard(.unstaged, in: folder, service: service)
            #expect(result.report == nil)
            #expect(try String(contentsOf: url, encoding: .utf8) == "original\n")
        }
    }

    @Test func `combining character after slash does not bypass guard`() async throws {
        try await withRepository { folder, _ in
            try await withTemporaryDirectory { outside in
                try FileManager.default.createSymbolicLink(at: folder.appending(path: "link"), withDestinationURL: outside)
                #expect(!RepositoryPathGuard.contains(GitPath("link/\u{0301}file"), in: folder))
            }
        }
    }

    @Test func `tracked directory replacement refused`() async throws {
        try await withRepository { folder, service in
            try await commitFile("notes", in: folder, service: service)
            try FileManager.default.removeItem(at: folder.appending(path: "notes"))
            let discarder = GitDiscarder(git: service, queue: RepositoryWriteQueue())
            let rawPlan = try await plan(.unstaged, in: folder, service: service)
            let prepared = try await discarder.prepare(rawPlan, folder: folder).get()
            try FileManager.default.createDirectory(at: folder.appending(path: "notes"), withIntermediateDirectories: false)
            try write("keep", "notes/new", in: folder)
            let outcome = await discarder.perform(prepared, folder: folder)
            #expect(await discarder.prepare(rawPlan, folder: folder) == .failure(.unsafePath(GitPath("notes"))))
            #expect(outcome.refusal == .unsafePath(GitPath("notes")))
            #expect(try String(contentsOf: folder.appending(path: "notes/new"), encoding: .utf8) == "keep")
        }
    }

    @Test func `edits after prepare are stale`() async throws {
        try await withRepository { folder, service in
            try await commitFile("file", in: folder, service: service)
            try write("modified", "file", in: folder)
            let discarder = GitDiscarder(git: service, queue: RepositoryWriteQueue())
            let rawPlan = try await plan(.unstaged, in: folder, service: service)
            let unprepared = await discarder.perform(rawPlan, folder: folder)
            #expect(unprepared.refusal == .stale)
            let prepared = try await discarder.prepare(rawPlan, folder: folder).get()
            try write("new content", "file", in: folder)
            let outcome = await discarder.perform(prepared, folder: folder)
            #expect(outcome.refusal == .stale)
            #expect(outcome.report?.contains(DiscardRefusal.stale.message) == true)
            #expect(try String(contentsOf: folder.appending(path: "file"), encoding: .utf8) == "new content")
        }
    }

    @Test func `new directory contents after prepare are stale`() async throws {
        try await withRepository { folder, service in
            try FileManager.default.createDirectory(at: folder.appending(path: "dir"), withIntermediateDirectories: false)
            try write("first", "dir/first", in: folder)
            let discarder = GitDiscarder(git: service, queue: RepositoryWriteQueue())
            let rawPlan = try await plan(.untracked, in: folder, service: service)
            let prepared = try await discarder.prepare(rawPlan, folder: folder).get()
            try write("second", "dir/second", in: folder)
            let outcome = await discarder.perform(prepared, folder: folder)
            #expect(outcome.refusal == .stale)
            #expect(try String(contentsOf: folder.appending(path: "dir/first"), encoding: .utf8) == "first")
            #expect(try String(contentsOf: folder.appending(path: "dir/second"), encoding: .utf8) == "second")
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
            try await body(folder, service)
        }
    }
}

private struct LockLastRestoreRunner: GitRunner {
    let runner: ProcessGitRunner

    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        if arguments.contains("restore"), arguments.last == "file200" {
            do {
                try Data().write(to: folder.appending(path: ".git/index.lock"))
            } catch {
                throw .failed(status: 1, message: String(describing: error))
            }
        }
        return try await runner.run(arguments, in: folder)
    }
}
