import CafecitoCore
import Foundation
import Testing

@Suite("WorktreeStartFolder")
struct WorktreeStartFolderTests {
    @Test func `choosing the current worktree keeps the exact subfolder`() {
        let folder = "/a/repo/Sources/"
        #expect(WorktreeStartFolder.startFolder(
            choosing: "/a/repo",
            currentFolder: folder,
            worktreePaths: ["/a/repo", "/a/other"],
        ) == folder)
    }

    @Test func `choosing another worktree starts at its root`() {
        #expect(WorktreeStartFolder.startFolder(
            choosing: "/a/other",
            currentFolder: "/a/repo/Sources",
            worktreePaths: ["/a/repo", "/a/other"],
        ) == "/a/other")
    }

    @Test func `trailing slashes are ignored and equal folders match`() {
        #expect(WorktreeStartFolder.containing(folder: "/a/repo", worktreePaths: ["/a/repo/"]) == "/a/repo/")
        #expect(WorktreeStartFolder.containing(folder: "/a/repo/", worktreePaths: ["/a/repo"]) == "/a/repo")
    }

    @Test func `similar path prefixes are not ancestors`() {
        #expect(WorktreeStartFolder.containing(folder: "/a/repo-2/x", worktreePaths: ["/a/repo"]) == nil)
        #expect(WorktreeStartFolder.containing(
            folder: "/a/repo-2/x",
            worktreePaths: ["/a/repo", "/a/repo-2"],
        ) == "/a/repo-2")
    }

    @Test func `folders outside all worktrees start at the chosen root`() {
        #expect(WorktreeStartFolder.containing(folder: "/elsewhere", worktreePaths: ["/a/repo"]) == nil)
        #expect(WorktreeStartFolder.startFolder(
            choosing: "/a/repo",
            currentFolder: "/elsewhere",
            worktreePaths: ["/a/repo"],
        ) == "/a/repo")
    }

    @Test func `the deepest containing worktree wins`() {
        let paths = ["/a/repo/nested", "/a/repo"]
        #expect(WorktreeStartFolder.containing(folder: "/a/repo/nested/x", worktreePaths: paths) == paths[0])
        #expect(WorktreeStartFolder.containing(folder: "/a/repo/nested/x", worktreePaths: Array(paths.reversed())) == paths[0])
    }

    @Test func `symlinks resolve to the same worktree while preserving the original folder`() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let worktree = root.appending(path: "repo", directoryHint: .isDirectory)
        let subfolder = worktree.appending(path: "Sources", directoryHint: .isDirectory)
        let link = root.appending(path: "link")
        try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: worktree)
        let folder = link.appending(path: "Sources").path
        #expect(WorktreeStartFolder.containing(folder: folder, worktreePaths: [worktree.path]) == worktree.path)
        #expect(WorktreeStartFolder.containing(folder: subfolder.path, worktreePaths: [link.path]) == link.path)
        #expect(WorktreeStartFolder.startFolder(
            choosing: worktree.path,
            currentFolder: folder,
            worktreePaths: [worktree.path],
        ) == folder)
    }

    @Test func `custom resolution applies to both folder and worktree paths`() {
        let resolve: (String) -> String = { path in
            path.replacing("/alias", with: "/actual")
        }
        #expect(WorktreeStartFolder.containing(
            folder: "/alias/repo/Sources",
            worktreePaths: ["/actual/repo"],
            resolve: resolve,
        ) == "/actual/repo")
        #expect(WorktreeStartFolder.startFolder(
            choosing: "/alias/repo",
            currentFolder: "/actual/repo/Sources",
            worktreePaths: ["/alias/repo"],
            resolve: resolve,
        ) == "/actual/repo/Sources")
    }
}
