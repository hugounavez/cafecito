import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("FileGitBranchReader", .timeLimit(.minutes(1)))
struct FileGitBranchReaderTests {
    private let reader = FileGitBranchReader()

    @Test func `finds the repository from a nested folder`() async throws {
        try await withTemporaryDirectory { directory in
            try write("ref: refs/heads/main\n", to: "repo/.git/HEAD", in: directory)
            let nested = directory.appending(path: "repo/a/b", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)

            #expect(reader.head(forDirectory: nested) == .branch("main"))
        }
    }

    @Test func `finds nothing outside a repository`() async throws {
        try await withTemporaryDirectory { directory in
            #expect(reader.head(forDirectory: directory) == nil)
            #expect(reader.head(forDirectory: directory.appending(path: "gone")) == nil)
        }
    }

    @Test(arguments: [false, true])
    func `follows the git file of a worktree`(isRelative: Bool) async throws {
        try await withTemporaryDirectory { directory in
            try write("ref: refs/heads/side\n", to: "main/.git/worktrees/side/HEAD", in: directory)
            let target = directory.appending(path: "main/.git/worktrees/side").path(percentEncoded: false)
            let link = isRelative ? "../main/.git/worktrees/side" : target
            try write("gitdir: \(link)\n", to: "side/.git", in: directory)

            #expect(reader.head(forDirectory: directory.appending(path: "side")) == .branch("side"))
        }
    }

    @Test(arguments: ["", "not a link", "gitdir: nowhere\n"])
    func `reports a broken git file instead of using an outer repository`(contents: String) async throws {
        try await withTemporaryDirectory { directory in
            try write("ref: refs/heads/outer\n", to: ".git/HEAD", in: directory)
            try write(contents, to: "inner/.git", in: directory)

            #expect(isUnreadable(reader.head(forDirectory: directory.appending(path: "inner"))))
        }
    }

    @Test func `refuses a head file that is too large`() async throws {
        try await withTemporaryDirectory { directory in
            let contents = "ref: refs/heads/main" + String(repeating: "\n", count: 5000)
            try write(contents, to: ".git/HEAD", in: directory)

            #expect(isUnreadable(reader.head(forDirectory: directory)))
        }
    }

    @Test func `does not wait on a pipe named HEAD`() async throws {
        try await withTemporaryDirectory { directory in
            let git = directory.appending(path: ".git", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: git, withIntermediateDirectories: true)
            #expect(mkfifo(git.appending(path: "HEAD").path(percentEncoded: false), 0o600) == 0)

            #expect(isUnreadable(reader.head(forDirectory: directory)))
        }
    }

    @Test func `does not follow a head file that is a link`() async throws {
        try await withTemporaryDirectory { directory in
            try write("ref: refs/heads/elsewhere\n", to: "other", in: directory)
            let git = directory.appending(path: ".git", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: git, withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(
                at: git.appending(path: "HEAD"),
                withDestinationURL: directory.appending(path: "other"),
            )

            #expect(isUnreadable(reader.head(forDirectory: directory)))
        }
    }

    @Test func `reports a head file without read permission`() async throws {
        try await withTemporaryDirectory { directory in
            try write("ref: refs/heads/main\n", to: ".git/HEAD", in: directory)
            let head = directory.appending(path: ".git/HEAD").path(percentEncoded: false)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: head)

            #expect(reader.head(forDirectory: directory) == .unreadable(reason: "Permission denied"))
        }
    }

    @Test func `agrees with git about branches, worktrees and detached commits`() async throws {
        try await withTemporaryDirectory { directory in
            let repository = directory.appending(path: "repo")
            let worktree = directory.appending(path: "tree")
            try git("init", "--initial-branch=trunk", repository.path(percentEncoded: false), in: directory)
            #expect(reader.head(forDirectory: repository) == .branch("trunk"))

            try git("commit", "--allow-empty", "--message=first", in: repository)
            try git("worktree", "add", "-b", "side", worktree.path(percentEncoded: false), in: repository)
            #expect(reader.head(forDirectory: worktree) == .branch("side"))

            try git("checkout", "--detach", in: worktree)
            let commit = try git("rev-parse", "HEAD", in: worktree)
            #expect(reader.head(forDirectory: worktree) == .detached(commit: String(commit.prefix(7))))
        }
    }

    private func isUnreadable(_ head: GitHead?) -> Bool {
        if case .unreadable = head { true } else { false }
    }

    private func write(_ text: String, to path: String, in directory: URL) throws {
        let url = directory.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    @discardableResult
    private func git(_ arguments: String..., in directory: URL) throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.arguments = ["-c", "user.name=test", "-c", "user.email=test@example.com"] + arguments
        process.currentDirectoryURL = directory
        process.environment = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]
        process.standardOutput = output
        process.standardError = Pipe()
        try process.run()
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
        return String(decoding: data, as: UTF8.self)
    }
}
