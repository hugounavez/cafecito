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
struct DiffLoaderRealRepositoryTests {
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

    private func loaded(_ row: ChangeRow, in folder: URL, service: GitService) async throws -> DiffViewModel {
        let result = await DiffLoader(git: service).load(row: row, folder: folder)
        guard case let .loaded(model) = result else {
            throw GitError.unexpectedOutput
        }
        return model
    }

    @Test func `staged from nested folder`() async throws {
        try await withRepository { folder, service in
            try write("original\n", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            try write("index\n", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            try write("worktree\n", "file", in: folder)
            let nested = folder.appending(path: "nested")
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
            let changes = try await rows(in: nested, service: service)
            #expect(changes.count == 2)
            let row = try #require(changes.first { $0.section == .staged })
            let model = try await loaded(row, in: nested, service: service)
            #expect(model.addedCount == 1)
            #expect(model.removedCount == 1)
            #expect(model.body == .rows([
                DiffDisplayRow(id: 0, kind: .hunkHeader, text: "@@ -1 +1 @@", oldNumber: nil, newNumber: nil),
                DiffDisplayRow(id: 1, kind: .removed, text: "original", oldNumber: 1, newNumber: nil),
                DiffDisplayRow(id: 2, kind: .added, text: "index", oldNumber: nil, newNumber: 1),
            ]))
        }
    }

    @Test func `unstaged from nested folder`() async throws {
        try await withRepository { folder, service in
            try write("original\n", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            try write("index\n", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            try write("worktree\n", "file", in: folder)
            let nested = folder.appending(path: "nested")
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
            let changes = try await rows(in: nested, service: service)
            #expect(changes.count == 2)
            let row = try #require(changes.first { $0.section == .unstaged })
            let model = try await loaded(row, in: nested, service: service)
            #expect(model.addedCount == 1)
            #expect(model.removedCount == 1)
            #expect(model.body == .rows([
                DiffDisplayRow(id: 0, kind: .hunkHeader, text: "@@ -1 +1 @@", oldNumber: nil, newNumber: nil),
                DiffDisplayRow(id: 1, kind: .removed, text: "index", oldNumber: 1, newNumber: nil),
                DiffDisplayRow(id: 2, kind: .added, text: "worktree", oldNumber: nil, newNumber: 1),
            ]))
            try write("index\n", "file", in: folder)
            let empty = try await loaded(row, in: nested, service: service)
            #expect(empty.body == .empty("No differences"))
        }
    }

    @Test func `untracked from nested folder`() async throws {
        try await withRepository { folder, service in
            try write("untracked\n", "- café file", in: folder)
            try Data([0, 1, 2]).write(to: folder.appending(path: "binary"))
            try Data(repeating: 65, count: 1_000_001).write(to: folder.appending(path: "large"))
            try write("gone\n", "gone", in: folder)
            let nested = folder.appending(path: "nested")
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: false)
            let changes = try await rows(in: nested, service: service)
            #expect(changes.count == 4)
            #expect(changes.allSatisfy { $0.section == .untracked })
            let loader = DiffLoader(git: service)
            let text = try #require(changes.first { $0.gitPath.display == "- café file" })
            let model = try await loaded(text, in: nested, service: service)
            #expect(model.addedCount == 1)
            #expect(model.removedCount == 0)
            guard case let .rows(lines) = model.body else {
                Issue.record("Expected diff rows")
                return
            }
            #expect(lines.contains { $0.kind == .added && $0.text == "untracked" })
            let binary = try #require(changes.first { $0.gitPath.display == "binary" })
            #expect(try await loaded(binary, in: nested, service: service).body == .binary("Binary or large file, not shown"))
            let large = try #require(changes.first { $0.gitPath.display == "large" })
            #expect(await loader.load(row: large, folder: nested) == .notShown("Binary or large file, not shown"))
            let gone = try #require(changes.first { $0.gitPath.display == "gone" })
            try FileManager.default.removeItem(at: folder.appending(path: "gone"))
            #expect(await loader.load(row: gone, folder: nested) == .failed("The file no longer exists."))
        }
    }

    @Test func `empty untracked file`() async throws {
        try await withRepository { folder, service in
            try write("", "empty", in: folder)
            let changes = try await rows(in: folder, service: service)
            let row = try #require(changes.first { $0.section == .untracked })
            let model = try await loaded(row, in: folder, service: service)
            #expect(model.title == "empty")
            #expect(model.addedCount == 0)
            #expect(model.removedCount == 0)
            #expect(model.body == .empty("Empty file"))
        }
    }

    @Test func `untracked diff path`() async throws {
        try await withRepository { folder, service in
            let name = "file.txt"
            try write("one\ntwo\n", name, in: folder)
            let changes = try await rows(in: folder, service: service)
            let row = try #require(changes.first { $0.section == .untracked })
            let model = try await loaded(row, in: folder, service: service)
            #expect(model.title == name)
            #expect(model.addedCount == 2)
            #expect(model.removedCount == 0)
            guard case let .git(arguments, allowedStatuses) = DiffRequest(row: row) else {
                Issue.record("Expected git diff request")
                return
            }
            let output = try await service.run(arguments, in: folder, allowedStatuses: allowedStatuses)
            let files = DiffParser.parse(output.standardOutput)
            #expect(files.count == 1)
            #expect(files.first?.path == name)
        }
    }

    @Test func `unstaged mode change`() async throws {
        try await withRepository { folder, service in
            _ = try await service.run(["config", "core.fileMode", "true"], in: folder)
            try write("original\n", "file", in: folder)
            let path = folder.appending(path: "file").path
            try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
            _ = try await service.run(["add", "file"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
            let changes = try await rows(in: folder, service: service)
            let row = try #require(changes.first { $0.section == .unstaged })
            let model = try await loaded(row, in: folder, service: service)
            #expect(model.addedCount == 0)
            #expect(model.removedCount == 0)
            #expect(model.body == .empty("Mode changed from 100644 to 100755"))
        }
    }

    @Test func `untracked dash filename`() async throws {
        try await withRepository { folder, service in
            try write("dash content\n", "-", in: folder)
            let changes = try await rows(in: folder, service: service)
            let row = try #require(changes.first { $0.gitPath.display == "-" && $0.section == .untracked })
            let model = try await loaded(row, in: folder, service: service)
            #expect(model.addedCount == 1)
            guard case let .rows(lines) = model.body else {
                Issue.record("Expected diff rows")
                return
            }
            #expect(lines.contains { $0.kind == .added && $0.text == "dash content" })
        }
    }

    @Test func `unchanged committed file has no row`() async throws {
        try await withRepository { folder, service in
            try write("original\n", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            #expect(try await rows(in: folder, service: service).isEmpty)
        }
    }

    @Test func `staged deletion`() async throws {
        try await withRepository { folder, service in
            try write("original\n", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            _ = try await service.run(["rm", "file"], in: folder)
            let changes = try await rows(in: folder, service: service)
            let row = try #require(changes.first { $0.section == .staged })
            let model = try await loaded(row, in: folder, service: service)
            #expect(model.kindLabel == "Deleted")
            #expect(model.removedCount == 1)
            #expect(model.addedCount == 0)
            guard case let .rows(lines) = model.body else {
                Issue.record("Expected diff rows")
                return
            }
            #expect(lines.contains { $0.kind == .removed && $0.text == "original" })
        }
    }

    @Test func `staged rename with edit`() async throws {
        try await withRepository { folder, service in
            let unchanged = (1 ... 20).map { "unchanged line \($0)\n" }.joined()
            try write(unchanged + "original\n", "old", in: folder)
            _ = try await service.run(["add", "old"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            _ = try await service.run(["mv", "old", "new"], in: folder)
            let originalRow = try #require(try await rows(in: folder, service: service).first)
            #expect(try await loaded(originalRow, in: folder, service: service).kindLabel == "Renamed (100% similarity)")
            try write(unchanged + "edited\n", "new", in: folder)
            _ = try await service.run(["add", "new"], in: folder)
            let changes = try await rows(in: folder, service: service)
            #expect(changes.count == 1)
            let row = try #require(changes.first { $0.section == .staged })
            let model = try await loaded(row, in: folder, service: service)
            #expect(model.kindLabel.hasPrefix("Renamed ("))
            #expect(model.kindLabel != "Renamed (100% similarity)")
            #expect(model.title == "old -> new")
            #expect(model.addedCount == 1)
            #expect(model.removedCount == 1)
        }
    }

    @Test func conflict() async throws {
        try await withRepository { folder, service in
            try write("original\n", "file", in: folder)
            _ = try await service.run(["add", "file"], in: folder)
            _ = try await service.run(["commit", "-m", "Initial"], in: folder)
            _ = try await service.run(["checkout", "-b", "other"], in: folder)
            try write("other\n", "file", in: folder)
            _ = try await service.run(["commit", "-am", "Other"], in: folder)
            _ = try await service.run(["checkout", "main"], in: folder)
            try write("main\n", "file", in: folder)
            _ = try await service.run(["commit", "-am", "Main"], in: folder)
            _ = try await service.run(["merge", "other"], in: folder, allowedStatuses: [1])
            let changes = try await rows(in: folder, service: service)
            let row = try #require(changes.first)
            #expect(row.section == .conflicts)
            #expect(await DiffLoader(git: service).load(row: row, folder: folder) == .notShown("Conflict: see conflict preview"))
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
