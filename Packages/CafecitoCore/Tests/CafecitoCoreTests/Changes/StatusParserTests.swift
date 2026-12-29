@testable import CafecitoCore
import Testing

struct StatusParserTests {
    @Test func empty() {
        #expect(StatusParser.parse("").isEmpty)
    }

    @Test func `staged only`() throws {
        let entry = try #require(StatusParser.parse("M  x\0").first)
        #expect(entry.path == "x")
        #expect(entry.index == .modified)
        #expect(entry.worktree == .unmodified)
        #expect(entry.isStaged)
        #expect(!entry.isUnstaged)
        #expect(entry.kind == .ordinary)
    }

    @Test func `unstaged only`() throws {
        let entry = try #require(StatusParser.parse(" M x\0").first)
        #expect(entry.index == .unmodified)
        #expect(entry.worktree == .modified)
        #expect(!entry.isStaged)
        #expect(entry.isUnstaged)
        #expect(entry.kind == .ordinary)
    }

    @Test func `staged and unstaged`() throws {
        let entry = try #require(StatusParser.parse("MM x\0").first)
        #expect(entry.index == .modified)
        #expect(entry.worktree == .modified)
        #expect(entry.isStaged)
        #expect(entry.isUnstaged)
        #expect(entry.kind == .ordinary)
    }

    @Test func added() throws {
        let entry = try #require(StatusParser.parse("A  x\0").first)
        #expect(entry.index == .added)
        #expect(entry.worktree == .unmodified)
        #expect(entry.isStaged)
        #expect(!entry.isUnstaged)
    }

    @Test func deleted() throws {
        let unstaged = try #require(StatusParser.parse(" D x\0").first)
        #expect(unstaged.index == .unmodified)
        #expect(unstaged.worktree == .deleted)
        #expect(!unstaged.isStaged)
        #expect(unstaged.isUnstaged)

        let staged = try #require(StatusParser.parse("D  x\0").first)
        #expect(staged.index == .deleted)
        #expect(staged.worktree == .unmodified)
        #expect(staged.isStaged)
        #expect(!staged.isUnstaged)
    }

    @Test func untracked() throws {
        let entry = try #require(StatusParser.parse("?? x\0").first)
        #expect(entry.isUntracked)
        #expect(!entry.isStaged)
        #expect(!entry.isUnstaged)
        #expect(entry.kind == .untracked)
    }

    @Test func ignored() throws {
        let entry = try #require(StatusParser.parse("!! x\0").first)
        #expect(entry.isIgnored)
        #expect(!entry.isStaged)
        #expect(!entry.isUnstaged)
        #expect(entry.kind == .ignored)
    }

    @Test(arguments: ["UU", "AA", "DD", "AU", "UA", "DU", "UD"])
    func conflicted(_ code: String) throws {
        let entry = try #require(StatusParser.parse("\(code) x\0").first)
        #expect(entry.isConflicted)
        #expect(entry.kind == .conflicted)
        #expect(!entry.isStaged)
        #expect(!entry.isUnstaged)
    }

    @Test func rename() throws {
        let entry = try #require(StatusParser.parse("R  new.txt\0old.txt\0").first)
        #expect(entry.path == "new.txt")
        #expect(entry.originalPath == "old.txt")
        #expect(entry.kind == .renamedOrCopied)
    }

    @Test func `rename with worktree edit`() throws {
        let entry = try #require(StatusParser.parse("RM new\0old\0").first)
        #expect(entry.path == "new")
        #expect(entry.originalPath == "old")
        #expect(entry.index == .renamed)
        #expect(entry.worktree == .modified)
        #expect(entry.kind == .renamedOrCopied)
    }

    @Test func copy() throws {
        let entry = try #require(StatusParser.parse("C  copy\0orig\0").first)
        #expect(entry.path == "copy")
        #expect(entry.originalPath == "orig")
        #expect(entry.kind == .renamedOrCopied)
    }

    @Test func `path with spaces`() throws {
        let entry = try #require(StatusParser.parse("M  my file.txt\0").first)
        #expect(entry.path == "my file.txt")
    }

    @Test func `unicode path`() throws {
        let entry = try #require(StatusParser.parse("M  café.txt\0").first)
        #expect(entry.path == "café.txt")
    }

    @Test func `record after rename is ordinary`() throws {
        let entries = StatusParser.parse("R  new.txt\0old.txt\0 M other.txt\0")
        #expect(entries.count == 2)
        #expect(entries[0].originalPath == "old.txt")
        let second = try #require(entries.dropFirst().first)
        #expect(second.path == "other.txt")
        #expect(second.originalPath == nil)
        #expect(second.worktree == .modified)
        #expect(second.kind == .ordinary)
    }

    @Test func `missing original path`() throws {
        let result = StatusParser.parseWithWarnings("R  new.txt\0")
        #expect(result.warnings == [.missingOriginalPath(path: "new.txt")])
        let entry = try #require(result.entries.first)
        #expect(entry.path == "new.txt")
        #expect(entry.originalPath == nil)
    }

    @Test func `malformed records are skipped`() {
        let result = StatusParser.parseWithWarnings("x\0M\0MMx path\0 M good.txt\0")
        #expect(result.warnings == [
            .malformedRecord("x"),
            .malformedRecord("M"),
            .malformedRecord("MMx path"),
        ])
        #expect(result.entries.count == 1)
        #expect(result.entries.first?.path == "good.txt")
    }

    @Test(arguments: ["M  a.txt\0", "M  a.txt"])
    func `trailing NUL`(_ input: String) {
        let entries = StatusParser.parse(input)
        #expect(entries.count == 1)
        #expect(entries.first?.path == "a.txt")
    }

    @Test func `type change`() throws {
        let staged = try #require(StatusParser.parse("T  x\0").first)
        #expect(staged.index == .typeChanged)
        #expect(staged.worktree == .unmodified)
        #expect(staged.isStaged)
        #expect(!staged.isUnstaged)

        let unstaged = try #require(StatusParser.parse(" T x\0").first)
        #expect(unstaged.index == .unmodified)
        #expect(unstaged.worktree == .typeChanged)
        #expect(!unstaged.isStaged)
        #expect(unstaged.isUnstaged)
    }

    @Test func `unknown code`() throws {
        let entry = try #require(StatusParser.parse("K  x\0").first)
        #expect(entry.index == .unknown("K"))
        #expect(entry.worktree == .unmodified)
        #expect(entry.kind == .ordinary)
    }
}
