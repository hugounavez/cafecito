import CafecitoCore
import Testing

struct DiffParserTests {
    @Test func plain() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.plain).first)
        #expect(file.kind == .modified)
        #expect(file.path == "single.txt")
        #expect(file.hunks.first?.lines == [
            DiffLine(kind: .context, text: "one", oldLineNumber: 1, newLineNumber: 1),
            DiffLine(kind: .removed, text: "two", oldLineNumber: 2, newLineNumber: nil),
            DiffLine(kind: .added, text: "TWO", oldLineNumber: nil, newLineNumber: 2),
        ])
        #expect(file.addedCount == 1)
        #expect(file.removedCount == 1)
    }

    @Test func added() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.added).first)
        #expect(file.kind == .added)
        #expect(file.oldPath == nil)
        #expect(file.newMode == "100644")
        #expect(file.addedCount == 2)
    }

    @Test func deleted() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.deleted).first)
        #expect(file.kind == .deleted)
        #expect(file.newPath == nil)
        #expect(file.oldMode == "100644")
        #expect(file.removedCount == 2)
    }

    @Test func rename() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.rename).first)
        #expect(file.kind == .renamed(similarity: 100))
        #expect(file.oldPath == "old-name.txt")
        #expect(file.newPath == "new-name.txt")
        #expect(file.hunks.isEmpty)
    }

    @Test func `rename edit`() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.renameEdit).first)
        #expect(file.kind == .renamed(similarity: 93))
        #expect(file.oldPath == "new-name.txt")
        #expect(file.newPath == "renamed-edit.txt")
        #expect(file.addedCount == 1)
        #expect(file.removedCount == 1)
    }

    @Test func copy() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.copy).first)
        #expect(file.kind == .copied(similarity: 97))
        #expect(file.oldPath == "plain.txt")
        #expect(file.newPath == "copy.txt")
        #expect(file.addedCount == 1)
    }

    @Test func mode() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.mode).first)
        #expect(file.kind == .modeChangeOnly)
        #expect(file.oldMode == "100644")
        #expect(file.newMode == "100755")
    }

    @Test func `multiple files`() {
        let result = DiffParser.parseWithWarnings(DiffFixtures.multi)
        #expect(result.warnings.isEmpty)
        #expect(result.files.map(\.path) == ["added.txt", "crlf.txt", "gone.txt", "mode.sh", "new-name.txt", "nonl.txt", "plain.txt", "ren-edit-src.txt", "single.txt", "tricky.txt"])
        let noRename = DiffParser.parseWithWarnings(DiffFixtures.noRename)
        #expect(noRename.warnings.isEmpty)
        #expect(noRename.files.first { $0.path == "old-name.txt" }?.kind == .deleted)
        #expect(noRename.files.first { $0.path == "new-name.txt" }?.kind == .added)
    }

    @Test func `multiple hunks`() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.multi).first { $0.path == "plain.txt" })
        #expect(file.hunks.map(\.oldStart) == [2, 22])
        #expect(file.hunks.map(\.newStart) == [2, 22])
        #expect(file.hunks.map(\.sectionHeading) == ["line 1", "line 21"])
        #expect(file.hunks.flatMap(\.lines).filter { $0.kind == .added }.map(\.newLineNumber) == [5, 25])
        #expect(file.hunks.flatMap(\.lines).filter { $0.kind == .removed }.map(\.oldLineNumber) == [5, 25])
        #expect(file.addedCount == 2)
        #expect(file.removedCount == 2)
    }

    @Test func `omitted counts`() throws {
        let hunk = try #require(DiffParser.parse(DiffFixtures.omitted).first?.hunks.first)
        #expect(hunk.oldCount == 1)
        #expect(hunk.newCount == 1)
        #expect(hunk.sectionHeading == nil)
    }

    @Test(arguments: ["", " \r\n\t", "garbage\n@@ -1 +1 @@\n-x"])
    func `empty or garbage`(_ text: String) {
        #expect(DiffParser.parseWithWarnings(text) == DiffParseResult(files: [], warnings: []))
    }

    @Test func `trailing newline`() {
        #expect(DiffParser.parseWithWarnings(DiffFixtures.plain) == DiffParser.parseWithWarnings(String(DiffFixtures.plain.dropLast())))
    }

    @Test func crlf() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.multi).first { $0.path == "crlf.txt" })
        #expect(file.hunks.first?.lines.map(\.text) == ["x\r", "y\r", "Z\r"])
        let headers = "diff --git a/x b/x\r\n--- a/x\r\n+++ b/x\r\n@@ -1 +1 @@\r\n-a\r\n+b\r\n"
        #expect(DiffParser.parse(headers).first?.hunks.first?.lines.map(\.text) == ["a\r", "b\r"])
    }

    @Test func lookalikes() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.lookalikes).first)
        #expect(file.path == "tricky.txt")
        #expect(file.hunks.first?.lines.map(\.text) == ["-- dashes", "++ plus", "--- removed dash", "+++ added plus", "mid"])
    }

    @Test func markers() throws {
        let hunk = try #require(DiffParser.parse(DiffFixtures.markers).first?.hunks.first)
        #expect(hunk.lines.map(\.kind) == [.removed, .noNewlineMarker, .added, .added, .noNewlineMarker])
        #expect(hunk.lines.filter { $0.kind == .noNewlineMarker }.allSatisfy {
            $0.text == "No newline at end of file" && $0.oldLineNumber == nil && $0.newLineNumber == nil
        })
    }

    @Test func spaces() throws {
        let file = try #require(DiffParser.parse(DiffFixtures.spaces).first)
        #expect(file.oldPath == "a b/x")
        #expect(file.newPath == "b b/y")
        #expect(DiffParser.parse("diff --git a/a b b/a b").first?.path == "a b")
    }

    @Test func malformed() {
        let result = DiffParser.parseWithWarnings("diff --git a/x b/x\n@@ nonsense\n--- a/wrong\n@@ -1 +1 @@\n-a\n+b")
        #expect(result.warnings == [.malformedHunkHeader("@@ nonsense")])
        #expect(result.files.first?.path == "x")
        #expect(result.files.first?.hunks.count == 1)
    }

    @Test func truncated() {
        let result = DiffParser.parseWithWarnings("diff --git a/x b/x\n@@ -1,2 +1,2 @@\n a\ndiff --git a/y b/y")
        #expect(result.warnings == [.truncatedHunk(path: "x", header: "@@ -1,2 +1,2 @@")])
        #expect(result.files.first?.hunks.first?.lines.count == 1)
        #expect(result.files.count == 2)
    }

    @Test func `huge numbers`() {
        let invalid = "@@ -999999999999999999999999 +1 @@"
        let result = DiffParser.parseWithWarnings("diff --git a/x b/x\n" + invalid)
        #expect(result.warnings == [.malformedHunkHeader(invalid)])
        let max = DiffParser.parseWithWarnings("diff --git a/x b/x\n@@ -\(Int.max) +\(Int.max) @@\n-a\n+b")
        #expect(max.warnings.isEmpty)
        #expect(max.files.first?.hunks.first?.lines.first?.oldLineNumber == Int.max)
    }

    @Test func `empty context and zero counts`() {
        let result = DiffParser.parseWithWarnings("diff --git a/x b/x\n@@ -1 +1 @@\n\n@@ -0,0 +0,0 @@")
        #expect(result.warnings.isEmpty)
        #expect(result.files.first?.hunks.map(\.lines.count) == [1, 0])
    }

    @Test func `quoted binary headers`() {
        let result = DiffParser.parseWithWarnings("diff --git \"a/x\" \"b/x\"\nBinary files a/x and b/x differ")
        #expect(result.files.count == 1)
        #expect(result.warnings.isEmpty)
        #expect(result.files.first?.path == "x")
        #expect(result.files.first?.isBinary == true)
    }

    @Test func `tab after spaced paths`() throws {
        let text = "diff --git a/x y.txt b/x y.txt\n--- a/x y.txt\t\n+++ b/x y.txt\t\n@@ -1 +1 @@\n-a\n+b\n"
        let file = try #require(DiffParser.parse(text).first)
        #expect(file.oldPath == "x y.txt")
        #expect(file.newPath == "x y.txt")
    }

    @Test func `excess body lines do not change metadata`() {
        let text = "diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n+b\n+++ b/wrong\n"
        let result = DiffParser.parseWithWarnings(text)
        #expect(result.files.first?.newPath == "x")
        #expect(!result.warnings.isEmpty)
    }

    @Test func `zero start with lines is malformed`() {
        let result = DiffParser.parseWithWarnings("diff --git a/x b/x\n@@ -0,1 +1 @@\n-a\n")
        #expect(result.warnings.contains(.malformedHunkHeader("@@ -0,1 +1 @@")))
    }

    @Test func `bare hunk marker is malformed`() {
        let result = DiffParser.parseWithWarnings("diff --git a/x b/x\n@@\n")
        #expect(result.warnings.contains(.malformedHunkHeader("@@")))
    }

    @Test func `tab separated hunk marker is malformed`() {
        let result = DiffParser.parseWithWarnings("diff --git a/x b/x\n@@\t-1 +1 @@\n+++ b/wrong\n")
        #expect(result.files.first?.newPath == "x")
        #expect(result.warnings.contains(.malformedHunkHeader("@@\t-1 +1 @@")))
    }
}
