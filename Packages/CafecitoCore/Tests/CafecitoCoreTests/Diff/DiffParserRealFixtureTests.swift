import CafecitoCore
import Testing

struct DiffParserRealFixtureTests {
    @Test(arguments: [RealDiffFixtures.defaultOutput, RealDiffFixtures.unquotedUnicode, RealDiffFixtures.binaryOutput])
    func `paths and kinds`(_ fixture: String) throws {
        let result = DiffParser.parseWithWarnings(fixture)
        #expect(result.warnings.isEmpty)
        for path in [" lead.txt", "trail.txt ", "sp ace.txt", "dir b/in b.txt", "back\\slash.txt", "q\"uote.txt", "tab\there.txt", "café.txt", "日本.txt"] {
            let file = try #require(result.files.first { $0.path == path })
            #expect(file.oldGitPath == GitPath(path))
            #expect(file.newGitPath == GitPath(path))
        }
        for path in ["bin big.bin", "bin mod.bin", "bin new.bin", "bin new sp.bin", "bin del.bin", "bin\"q.bin"] {
            let file = try #require(result.files.first { $0.path == path })
            #expect(file.isBinary)
            #expect(file.hunks.isEmpty)
        }
        let added = try #require(result.files.first { $0.path == "bin new sp.bin" })
        #expect(added.kind == .added)
        #expect(added.oldPath == nil)
        let deleted = try #require(result.files.first { $0.path == "bin del.bin" })
        #expect(deleted.kind == .deleted)
        #expect(deleted.newPath == nil)
        let mode = try #require(result.files.first { $0.path == "bin mode.bin" })
        #expect(mode.kind == .modeChangeOnly)
        #expect(!mode.isBinary)
        let rename = try #require(result.files.first { $0.path == "bin ren new.bin" })
        #expect(rename.kind == .renamed(similarity: 100))
        #expect(rename.oldPath == "bin ren.bin")
        #expect(!rename.isBinary)
        let empty = try #require(result.files.first { $0.path == "empty new.txt" })
        #expect(empty.kind == .added)
        #expect(empty.newMode == "100644")
        #expect(empty.hunks.isEmpty)
        #expect(empty.oldPath == nil)
        #expect(result.files.first { $0.path == "link" }?.fileType == .symlink)
        #expect(result.files.first { $0.path == "run me.sh" }?.kind == .modeChangeOnly)
    }

    @Test func `binary sizes`() {
        let files = DiffParser.parse(RealDiffFixtures.binaryOutput)
        #expect(files.first { $0.path == "bin big.bin" }?.binarySizes == nil)
        #expect(files.first { $0.path == "bin mod.bin" }?.binarySizes == BinarySizes(old: 301, new: 321))
        #expect(files.first { $0.path == "bin del.bin" }?.binarySizes == BinarySizes(old: 101, new: 0))
        #expect(files.first { $0.path == "bin new.bin" }?.binarySizes == BinarySizes(old: 0, new: 151))
        #expect(files.first { $0.path == "bin new sp.bin" }?.binarySizes == BinarySizes(old: 0, new: 91))
        #expect(files.first { $0.path == "bin\"q.bin" }?.binarySizes == BinarySizes(old: 101, new: 121))
    }

    @Test func copy() throws {
        let result = DiffParser.parseWithWarnings(RealDiffFixtures.copyDetection)
        #expect(result.warnings.isEmpty)
        let file = try #require(result.files.first { $0.path == "cp dst copy.txt" })
        #expect(file.kind == .copied(similarity: 90))
        #expect(file.oldPath == "cp src.txt")
    }

    @Test func `invalid UTF 8`() throws {
        let result = DiffParser.parseWithWarnings(RealDiffFixtures.invalidUTF8Path)
        #expect(result.warnings.isEmpty)
        let path = try #require(result.files.first { $0.path == "bad�.txt" }?.gitPath)
        #expect(path.bytes == Array("bad".utf8) + [255] + Array(".txt".utf8))
        #expect(!path.isValidUTF8)
    }

    @Test func combined() {
        let result = DiffParser.parseWithWarnings(RealDiffFixtures.combinedConflict)
        #expect(result.files.isEmpty)
        #expect(result.warnings == [.skippedCombinedDiff("diff --cc conf.txt")])
    }

    @Test func submodules() throws {
        let changed = try #require(DiffParser.parse(RealDiffFixtures.submoduleChange).first)
        #expect(changed.fileType == .submodule)
        #expect(changed.kind == .modified)
        #expect(changed.addedCount == 1)
        #expect(changed.hunks.first?.lines.last?.text.hasPrefix("Subproject commit ") == true)
        let removed = try #require(DiffParser.parse(RealDiffFixtures.submoduleRemoval).first)
        #expect(removed.fileType == .submodule)
        #expect(removed.kind == .deleted)
        #expect(removed.newPath == nil)
        #expect(removed.removedCount == 1)
    }
}
