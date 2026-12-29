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
struct GitWriterRealRepositoryTests {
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

    private func perform(
        _ action: GitWriteAction, in folder: URL, service: GitService,
    ) async throws {
        let changes = try await rows(in: folder, service: service)
        try #require(!changes.isEmpty)
        let result = await GitWriter(git: service).perform(
            GitWriteRequest(action: action, rows: changes), folder: folder,
        )
        #expect(result.failure == nil)
    }

    @Test func `stage modified`() async throws {
        try await withRepository { folder, service in
            try await commitFile("file", in: folder, service: service)
            try write("modified\n", "file", in: folder)
            try await perform(.stage, in: folder, service: service)
            #expect(try await status(in: folder, service: service) == "M  file\0")
        }
    }

    @Test func `stage untracked`() async throws {
        try await withRepository { folder, service in
            try write("new", "file", in: folder)
            try await perform(.stage, in: folder, service: service)
            #expect(try await status(in: folder, service: service) == "A  file\0")
        }
    }

    @Test func `stage deleted tracked file`() async throws {
        try await withRepository { folder, service in
            try await commitFile("file", in: folder, service: service)
            try FileManager.default.removeItem(at: folder.appending(path: "file"))
            try await perform(.stage, in: folder, service: service)
            #expect(try await status(in: folder, service: service) == "D  file\0")
        }
    }

    @Test func `unstage and restage rename`() async throws {
        try await withRepository { folder, service in
            try await commitFile("a", in: folder, service: service)
            _ = try await service.run(["mv", "a", "b"], in: folder)
            let changes = try await rows(in: folder, service: service)
            try #require(changes.count == 1)
            let row = try #require(changes.first)
            #expect(row.section == .staged)
            #expect(row.kind == .renamed)
            #expect(row.gitPath == GitPath("b"))
            #expect(row.originalGitPath == GitPath("a"))

            let writer = GitWriter(git: service)
            let result = await writer.perform(
                GitWriteRequest(action: .unstage, rows: [row]), folder: folder,
            )
            #expect(result.failure == nil)
            #expect(try await status(in: folder, service: service) == " D a\0?? b\0")

            try await perform(.stage, in: folder, service: service)
            #expect(try await status(in: folder, service: service) == "R  b\0a\0")
        }
    }

    @Test func `unstage with head`() async throws {
        try await withRepository { folder, service in
            try await commitFile("file", in: folder, service: service)
            try write("modified", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            try await perform(.unstage, in: folder, service: service)
            #expect(try await status(in: folder, service: service) == " M file\0")
        }
    }

    @Test func `unstage without head`() async throws {
        try await withRepository { folder, service in
            try write("new", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            let changes = try await rows(in: folder, service: service)
            let request = GitWriteRequest(action: .unstage, rows: changes)
            let writer = GitWriter(git: service)
            #expect(await writer.perform(request, folder: folder).failure == nil)
            #expect(await writer.perform(request, folder: folder).failure == nil)
            #expect(try await status(in: folder, service: service) == "?? file\0")
        }
    }

    @Test func `stage all and unstage all with head`() async throws {
        try await withRepository { folder, service in
            try await commitFile("tracked", in: folder, service: service)
            try write("modified", "tracked", in: folder)
            try write("new", "new", in: folder)
            let writer = GitWriter(git: service)
            #expect(await writer.perform(.all(.stage), folder: folder).failure == nil)
            #expect(try await status(in: folder, service: service) == "A  new\0M  tracked\0")
            #expect(await writer.perform(.all(.unstage), folder: folder).failure == nil)
            #expect(try await status(in: folder, service: service) == " M tracked\0?? new\0")
        }
    }

    private func createMergeConflict(in folder: URL, service: GitService) async throws {
        try await commitFile("conflict[*]", in: folder, service: service)
        try await commitFile("tracked", in: folder, service: service)
        _ = try await service.run(["checkout", "-b", "other"], in: folder)
        try write("other branch\n", "conflict[*]", in: folder)
        _ = try await service.run(["commit", "-am", "Other"], in: folder)
        _ = try await service.run(["checkout", "main"], in: folder)
        try write("main branch\n", "conflict[*]", in: folder)
        _ = try await service.run(["commit", "-am", "Main"], in: folder)
        let merge = try await service.run(["merge", "other"], in: folder, allowedStatuses: [1])
        #expect(merge.status == 1)
    }

    @Test func `stage non conflicted file during merge`() async throws {
        try await withRepository { folder, service in
            try await createMergeConflict(in: folder, service: service)
            try write("modified", "tracked", in: folder)
            try #require(try await status(in: folder, service: service) == "UU conflict[*]\0 M tracked\0")
            let changes = try await rows(in: folder, service: service)
            let row = try #require(changes.first { $0.section == .unstaged && $0.gitPath == GitPath("tracked") })
            let result = await GitWriter(git: service).perform(
                GitWriteRequest(action: .stage, rows: [row]), folder: folder,
            )
            #expect(result.failure == nil)
            #expect(try await status(in: folder, service: service) == "UU conflict[*]\0M  tracked\0")
        }
    }

    @Test func `unstage all without head`() async throws {
        try await withRepository { folder, service in
            try write("one", "a", in: folder)
            try write("two", "b", in: folder)
            _ = try await service.run(["add", "-A"], in: folder)
            #expect(await GitWriter(git: service).perform(.all(.unstage), folder: folder).failure == nil)
            #expect(try await status(in: folder, service: service) == "?? a\0?? b\0")
        }
    }

    @Test func `stage exact filenames`() async throws {
        try await withRepository { folder, service in
            let names = ["-x", "with space\nnewline \"q\" é"]
            for name in names {
                try write("content", name, in: folder)
            }
            try write("unrelated", "other", in: folder)
            let changes = try await rows(in: folder, service: service)
            let selected = changes.filter { names.contains($0.gitPath.display) }
            try #require(selected.count == 2)
            let result = await GitWriter(git: service).perform(
                GitWriteRequest(action: .stage, rows: selected), folder: folder,
            )
            #expect(result.failure == nil)
            #expect(try await status(in: folder, service: service) == "A  -x\0A  with space\nnewline \"q\" é\0?? other\0")
        }
    }

    @Test func `stage from nested folder`() async throws {
        try await withRepository { folder, service in
            try write("new", "outside", in: folder)
            let nested = folder.appending(path: "nested")
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
            try await perform(.stage, in: nested, service: service)
            #expect(try await status(in: folder, service: service) == "A  outside\0")
        }
    }

    @Test func `index lock failure and retry`() async throws {
        try await withRepository { folder, service in
            try write("new", "file", in: folder)
            let request = try await GitWriteRequest(action: .stage, rows: rows(in: folder, service: service))
            let lock = folder.appending(path: ".git/index.lock")
            try Data().write(to: lock)
            let writer = GitWriter(git: service)
            let result = await writer.perform(request, folder: folder)
            let failure = try #require(result.failure)
            #expect(failure.isIndexLocked)
            #expect(failure.message.contains("index.lock"))
            #expect(try await status(in: folder, service: service) == "?? file\0")

            try FileManager.default.removeItem(at: lock)
            #expect(await writer.perform(request, folder: folder).failure == nil)
            #expect(try await status(in: folder, service: service) == "A  file\0")
        }
    }

    @Test func `non repository failure`() async throws {
        try await withTemporaryDirectory { folder in
            let service = GitService(runner: ProcessGitRunner(
                timeout: .seconds(20), environment: isolatedEnvironment(in: folder),
            ))
            let result = await GitWriter(git: service).perform(.all(.stage), folder: folder)
            let failure = try #require(result.failure)
            #expect(!failure.isIndexLocked)
            #expect(!failure.message.isEmpty)
        }
    }

    @Test func `partial failure preserves completed chunk`() async throws {
        try await withRepository { folder, service in
            let names = (1 ... 201).map { String(format: "file-%03d", $0) }
            for name in names {
                try write("new", name, in: folder)
            }
            let changes = try await rows(in: folder, service: service)
            #expect(changes.map(\.gitPath.display) == names)
            let request = GitWriteRequest(action: .stage, rows: changes)
            let missing = try #require(names.last)
            try FileManager.default.removeItem(at: folder.appending(path: missing))

            let result = await GitWriter(git: service).perform(request, folder: folder)
            let failure = try #require(result.failure)
            #expect(failure.failedPaths == [missing])
            #expect(failure.summary.contains("1 of 2 steps"))
            let expected = names.dropLast().map { "A  \($0)\0" }.joined()
            #expect(try await status(in: folder, service: service) == expected)
        }
    }

    @Test func `invalid UTF 8 prevents all writes`() async throws {
        try await withRepository { folder, service in
            try write("new", "file", in: folder)
            let validRows = try await rows(in: folder, service: service)
            let invalidPath = GitPath(bytes: [0xFF])
            let invalidRows = ChangesModel(entries: [
                StatusEntry(gitPath: invalidPath, originalGitPath: nil, index: .untracked, worktree: .untracked),
            ]).sections.flatMap(\.rows)
            let request = GitWriteRequest(action: .stage, rows: validRows + invalidRows)
            let result = await GitWriter(git: service).perform(request, folder: folder)
            let failure = try #require(result.failure)
            #expect(failure.message == "Git cannot be given paths that are not valid UTF-8; nothing was changed.")
            #expect(failure.failedPaths == [invalidPath.display])
            #expect(try await status(in: folder, service: service) == "?? file\0")
        }
    }

    @Test func `stage untracked directory`() async throws {
        try await withRepository { folder, service in
            try FileManager.default.createDirectory(at: folder.appending(path: "dir/sub"), withIntermediateDirectories: true)
            try write("one", "dir/a", in: folder)
            try write("two", "dir/sub/b", in: folder)
            let changes = try await rows(in: folder, service: service)
            try #require(changes.count == 1)
            let row = try #require(changes.first)
            #expect(row.gitPath == GitPath("dir/"))
            #expect(row.section == .untracked)
            let result = await GitWriter(git: service).perform(
                GitWriteRequest(action: .stage, rows: [row]), folder: folder,
            )
            #expect(result.failure == nil)
            #expect(try await status(in: folder, service: service) == "A  dir/a\0A  dir/sub/b\0")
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
