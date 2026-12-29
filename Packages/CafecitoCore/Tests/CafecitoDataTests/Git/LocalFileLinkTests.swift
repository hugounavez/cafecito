import CafecitoCore
import CafecitoData
import Foundation
import Testing

struct LocalFileLinkTests {
    private func makeRepository() throws -> (top: String, cleanup: () -> Void) {
        let base = FileManager.default.temporaryDirectory.appending(path: "cafecito-link-\(UUID().uuidString)")
        let top = base.appending(path: "repo")
        try FileManager.default.createDirectory(at: top.appending(path: "Sources"), withIntermediateDirectories: true)
        try Data().write(to: top.appending(path: "Sources/Main.swift"))
        // Git reports the real path of the top level.
        let real = URL(filePath: top.path).resolvingSymlinksInPath().path
        return (real, { try? FileManager.default.removeItem(at: base) })
    }

    @Test func `a file below a symlinked directory resolves to the real repository path`() throws {
        let (top, cleanup) = try makeRepository()
        defer { cleanup() }
        let alias = URL(filePath: top).deletingLastPathComponent().appending(path: "alias").path
        try FileManager.default.createSymbolicLink(atPath: alias, withDestinationPath: top)
        let link = FileLinkResolver.local().link(for: alias + "/Sources/Main.swift", tabDirectory: nil, repositoryTop: top)
        #expect(link == .inRepository(path: GitPath("Sources/Main.swift"), fileName: "Main.swift"))
    }

    @Test func `a symlink leaf stays literal even when it points outside`() throws {
        let (top, cleanup) = try makeRepository()
        defer { cleanup() }
        try FileManager.default.createSymbolicLink(atPath: top + "/link.swift", withDestinationPath: "/etc/hosts")
        let link = FileLinkResolver.local().link(for: top + "/link.swift", tabDirectory: nil, repositoryTop: top)
        #expect(link == .inRepository(path: GitPath("link.swift"), fileName: "link.swift"))
    }

    @Test func `a symlink to a folder is still a file link`() throws {
        let (top, cleanup) = try makeRepository()
        defer { cleanup() }
        try FileManager.default.createSymbolicLink(atPath: top + "/linkdir", withDestinationPath: top + "/Sources")
        let link = FileLinkResolver.local().link(for: top + "/linkdir", tabDirectory: nil, repositoryTop: top)
        #expect(link == .inRepository(path: GitPath("linkdir"), fileName: "linkdir"))
    }

    @Test func `a deleted file below an existing folder still resolves`() throws {
        let (top, cleanup) = try makeRepository()
        defer { cleanup() }
        let link = FileLinkResolver.local().link(for: top + "/Sources/Gone.swift", tabDirectory: nil, repositoryTop: top)
        #expect(link == .inRepository(path: GitPath("Sources/Gone.swift"), fileName: "Gone.swift"))
    }

    @Test func `a folder on disk gets no link`() throws {
        let (top, cleanup) = try makeRepository()
        defer { cleanup() }
        #expect(FileLinkResolver.local().link(for: top + "/Sources", tabDirectory: nil, repositoryTop: top) == .directory)
    }

    @Test func `paths outside the repository get no link`() throws {
        let (top, cleanup) = try makeRepository()
        defer { cleanup() }
        let resolver = FileLinkResolver.local(home: "/Users/someone")
        #expect(resolver.link(for: "/tmp/x", tabDirectory: nil, repositoryTop: top) == .outsideRepository)
        #expect(resolver.link(for: "~/.config/x", tabDirectory: nil, repositoryTop: top) == .outsideRepository)
    }
}
