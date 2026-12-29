// `git status --porcelain=v1` without -z: one "XY path" record per line.
// Paths are C-style quoted when needed (spaces always quoted); renames read
// `R  "original" -> "new"` with the original path first.
import CafecitoCore
import Foundation
import Testing

struct StatusParserLineFormatTests {
    @Test func plainRecord() throws {
        let input = #"""
        M  a.txt
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.path == "a.txt")
        #expect(entry.index == .modified)
        #expect(entry.worktree == .unmodified)
    }

    @Test func quotedPathWithSpace() throws {
        let input = #"""
        ?? "a b.txt"
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.path == "a b.txt")
        #expect(entry.isUntracked)
        #expect(entry.kind == .untracked)
    }

    @Test func octalEscapes() throws {
        let input = #"""
        M  "caf\303\251.txt"
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.path == "café.txt")
    }

    @Test func cStyleEscapes() throws {
        let input = #"""
        M  "tab\there.txt"
        M  "bin\"q.bin"
        M  "back\\slash.txt"
        """#
        let entries = StatusParser.parse(input, format: .lines)
        #expect(entries.map(\.path) == ["tab\there.txt", "bin\"q.bin", "back\\slash.txt"])
    }

    @Test func quotedRename() throws {
        let input = #"""
        R  "ren src.txt" -> "same copy ren.txt"
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.path == "same copy ren.txt")
        #expect(entry.originalPath == "ren src.txt")
        #expect(entry.index == .renamed)
        #expect(entry.kind == .renamedOrCopied)
    }

    @Test func unquotedRename() throws {
        let input = #"""
        R  old.txt -> new.txt
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.path == "new.txt")
        #expect(entry.originalPath == "old.txt")
        #expect(entry.kind == .renamedOrCopied)
    }

    @Test func quotedNameContainingArrow() throws {
        let input = #"""
        R  "a -> b" -> c.txt
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.path == "c.txt")
        #expect(entry.originalPath == "a -> b")
    }

    @Test func copyRecord() throws {
        let input = #"""
        C  "cp src.txt" -> "cp dst copy.txt"
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.path == "cp dst copy.txt")
        #expect(entry.originalPath == "cp src.txt")
        #expect(entry.index == .copied)
        #expect(entry.kind == .renamedOrCopied)
    }

    @Test func invalidUTF8BytesArePreserved() throws {
        let input = #"""
        AD "bad\377.txt"
        """#
        let entry = try #require(StatusParser.parse(input, format: .lines).first)
        #expect(entry.gitPath.bytes.contains(0xff))
        #expect(!entry.gitPath.isValidUTF8)
    }

    @Test func unterminatedQuoteIsMalformed() {
        let input = #"""
        M  "abc
        """#
        let result = StatusParser.parseWithWarnings(input, format: .lines)
        #expect(result.warnings == [.malformedRecord(#"M  "abc"#)])
        #expect(result.entries.isEmpty)
    }

    @Test func renameWithoutArrowWarns() throws {
        let input = #"""
        R  new.txt
        """#
        let result = StatusParser.parseWithWarnings(input, format: .lines)
        #expect(result.warnings == [.missingOriginalPath(path: "new.txt")])
        let entry = try #require(result.entries.first)
        #expect(entry.path == "new.txt")
        #expect(entry.originalPath == nil)
    }

    @Test func emptyInput() {
        let result = StatusParser.parseWithWarnings("", format: .lines)
        #expect(result.entries.isEmpty)
        #expect(result.warnings.isEmpty)
    }

    @Test func missingTrailingNewline() throws {
        let entry = try #require(StatusParser.parse(#"M  a.txt"#, format: .lines).first)
        #expect(entry.path == "a.txt")
    }

    @Test func multipleRecords() {
        let input = #"""
        M  a.txt
        M  b.txt
        """#
        let result = StatusParser.parseWithWarnings(input, format: .lines)
        #expect(result.warnings.isEmpty)
        #expect(result.entries.map(\.path) == ["a.txt", "b.txt"])
    }

    @Test func dataInput() throws {
        let data = Data("M  a.txt\n".utf8)
        let entry = try #require(StatusParser.parse(data, format: .lines).first)
        #expect(entry.path == "a.txt")
    }

    @Test func statusLinesFixture() throws {
        let result = StatusParser.parseWithWarnings(RealDiffFixtures.statusLines, format: .lines)
        #expect(result.warnings.isEmpty)
        #expect(result.entries.count == RealDiffFixtures.statusLines.split(separator: "\n").count)
        for path in [" lead.txt", "trail.txt ", "bin\"q.bin", "dir b/in b.txt", "tab\there.txt", "日本.txt"] {
            #expect(result.entries.contains { $0.path == path })
        }
        let rename = try #require(result.entries.first { $0.path == "ren dst.txt" })
        #expect(rename.originalPath == "same.txt")
        #expect(rename.kind == .renamedOrCopied)
    }

    @Test func statusLinesUnquotedFixture() throws {
        let result = StatusParser.parseWithWarnings(RealDiffFixtures.statusLinesUnquoted, format: .lines)
        #expect(result.warnings.isEmpty)
        #expect(RealDiffFixtures.statusLinesUnquoted.contains("M  café.txt\n"))
        let entry = try #require(result.entries.first { $0.path == "café.txt" })
        #expect(entry.gitPath.isValidUTF8)
    }

    @Test func statusConflictFixture() throws {
        let result = StatusParser.parseWithWarnings(RealDiffFixtures.statusConflict, format: .lines)
        #expect(result.warnings.isEmpty)
        let entry = try #require(result.entries.first)
        #expect(entry.path == "conf.txt")
        #expect(entry.index == .added)
        #expect(entry.worktree == .added)
        #expect(entry.isConflicted)
        #expect(entry.kind == .conflicted)
    }

    @Test func nulFixtureMatchesLinesFixture() {
        // The default format is .nulSeparated, where a rename's original path
        // is the record that follows; .lines reads both paths from one record.
        let nul = StatusParser.parse(RealDiffFixtures.statusNUL)
        let lines = StatusParser.parse(RealDiffFixtures.statusLines, format: .lines)
        #expect(Set(nul.map(\.path)) == Set(lines.map(\.path)))
        // Tuples are not Hashable, so encode each rename as "path\0original" for the Set.
        func renames(_ entries: [StatusEntry]) -> Set<String> {
            Set(entries.filter { $0.kind == .renamedOrCopied }
                .map { "\($0.path)\0\($0.originalPath ?? "")" })
        }
        #expect(renames(nul) == renames(lines))
    }

    @Test func nulRenameKeepsRawInvalidUTF8Bytes() throws {
        let new: [UInt8] = Array("new".utf8) + [0xff]
        let old: [UInt8] = Array("old".utf8) + [0xfe, 0x80]
        let data = Data(Array("R  ".utf8) + new + [0] + old + [0])
        let entry = try #require(StatusParser.parse(data).first)
        #expect(entry.gitPath.bytes == new)
        #expect(entry.originalGitPath?.bytes == old)
        #expect(!entry.gitPath.isValidUTF8)
    }
}
