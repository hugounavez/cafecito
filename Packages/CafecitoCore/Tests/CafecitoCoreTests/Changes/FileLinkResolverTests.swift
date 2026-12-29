import CafecitoCore
import Testing

@Suite("FileLinkResolver")
struct FileLinkResolverTests {
    private let top = "/repo"

    private func link(
        _ path: String,
        tab: String? = "/repo",
        top: String? = "/repo",
        resolver: FileLinkResolver = FileLinkResolver(home: "/Users/me"),
    ) -> ChangedFileLink {
        resolver.link(for: path, tabDirectory: tab, repositoryTop: top)
    }

    private func inside(_ path: String, _ name: String) -> ChangedFileLink {
        .inRepository(path: GitPath(path), fileName: name)
    }

    @Test func `an absolute path inside the repository links`() {
        #expect(link("/repo/Sources/Main.swift") == inside("Sources/Main.swift", "Main.swift"))
    }

    @Test func `a relative path resolves against the tab directory`() {
        #expect(link("Main.swift", tab: "/repo/Sources") == inside("Sources/Main.swift", "Main.swift"))
        #expect(link("../a.swift", tab: "/repo/Sources") == inside("a.swift", "a.swift"))
    }

    @Test func `dots and repeated slashes are cleaned`() {
        #expect(link("./a//b.swift") == inside("a/b.swift", "b.swift"))
        #expect(link("/repo/x/../a/./b.swift") == inside("a/b.swift", "b.swift"))
    }

    @Test func `a path that climbs out of the repository is outside`() {
        #expect(link("/repo/a/../../etc/passwd") == .outsideRepository)
        #expect(link("../outside.swift") == .outsideRepository)
        #expect(link("/tmp/x") == .outsideRepository)
        #expect(link("/") == .directory)
    }

    @Test func `a sibling folder sharing the name prefix is outside`() {
        #expect(link("/repoX/a.swift") == .outsideRepository)
    }

    @Test func `a home path is expanded and can be outside`() {
        #expect(link("~/.config/x") == .outsideRepository)
        let home = FileLinkResolver(home: "/repo/home")
        #expect(link("~/a.swift", resolver: home) == inside("home/a.swift", "a.swift"))
    }

    @Test func `the repository root and trailing slashes are directories`() {
        #expect(link("/repo") == .directory)
        #expect(link("/repo/") == .directory)
        #expect(link("/repo/Sources/") == .directory)
        #expect(link(".") == .directory)
        #expect(link("/repo/Sources/.") == .directory)
        #expect(link("/repo/Sources/..") == .directory)
    }

    @Test func `a folder found on disk is a directory`() {
        let resolver = FileLinkResolver(isDirectory: { $0 == "/repo/Sources" })
        #expect(link("/repo/Sources", resolver: resolver) == .directory)
        #expect(link("/repo/Sources/a.swift", resolver: resolver) == inside("Sources/a.swift", "a.swift"))
    }

    @Test func `without a repository nothing links`() {
        #expect(link("/repo/a.swift", top: nil) == .notInCurrentRepository)
        #expect(ChangedFileLink.notInCurrentRepository.tooltip == "Not in the current repository")
    }

    @Test func `unusable paths get no link and no tooltip`() {
        #expect(link("") == .unusable)
        #expect(link("a.swift", tab: nil) == .unusable)
        #expect(link("a.swift", tab: "relative") == .unusable)
        #expect(link("~/x", resolver: FileLinkResolver()) == .unusable)
        #expect(link("/repo/a\0b") == .unusable)
        #expect(link("/repo/" + String(repeating: "a", count: FileLinkResolver.maxPathBytes)) == .unusable)
        #expect(ChangedFileLink.unusable.tooltip == nil)
        #expect(ChangedFileLink.directory.tooltip == nil)
        #expect(ChangedFileLink.outsideRepository.tooltip == "Outside this repository")
    }

    @Test func `spaces unicode and newlines are kept exactly`() {
        #expect(link("/repo/My Dir/a b.swift") == inside("My Dir/a b.swift", "a b.swift"))
        #expect(link("/repo/ñandú/café.swift") == inside("ñandú/café.swift", "café.swift"))
        #expect(link("/repo/a\nb.swift") == inside("a\nb.swift", "a\nb.swift"))
    }

    @Test func `a repository folder differing only by case still matches`() {
        #expect(link("/REPO/a.swift") == inside("a.swift", "a.swift"))
    }

    @Test func `symlinks are resolved for the parent folder and the top only`() {
        let resolver = FileLinkResolver(canonicalize: { path in
            path.hasPrefix("/var/") ? "/private" + path : path
        })
        #expect(link("/var/repo/Sources/a.swift", top: "/private/var/repo", resolver: resolver) == inside("Sources/a.swift", "a.swift"))
        #expect(link("/var/repo/Sources/a.swift", top: "/var/repo", resolver: resolver) == inside("Sources/a.swift", "a.swift"))
    }

    @Test func `dot dot follows the real folder behind a symlinked prefix`() {
        let resolver = FileLinkResolver(canonicalize: { $0 == "/repo/link" ? "/repo/real/deep" : $0 })
        #expect(link("/repo/link/../a.swift", resolver: resolver) == inside("real/a.swift", "a.swift"))
        #expect(link("../a.swift", tab: "/repo/link", resolver: resolver) == inside("real/a.swift", "a.swift"))
    }

    @Test func `the same file in a different repository is outside`() {
        #expect(link("/other/a.swift", top: "/repo") == .outsideRepository)
    }
}
