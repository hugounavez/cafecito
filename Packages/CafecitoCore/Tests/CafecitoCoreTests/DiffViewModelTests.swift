import CafecitoCore
import Testing

struct DiffViewModelTests {
    private let patch = """
        diff --git a/file b/file
        --- a/file
        +++ b/file
        @@ -2,2 +2,3 @@
         context
        -old
        +new
        +
        \\ No newline at end of file
        @@ -10 +11 @@
        -another
        +replacement
        """

    private func row(_ status: String = "M ") throws -> ChangeRow {
        try #require(ChangesModel(entries: StatusParser.parse("\(status) file\0")).sections.first?.rows.first)
    }

    @Test func `maps counts line numbers markers and accessible labels`() throws {
        let model = DiffViewModel(row: try row(), files: DiffParser.parse(patch))
        #expect(model.title == "file")
        #expect(model.summary == "Modified, Staged changes, 3 added, 2 removed")
        #expect(model.addedCount == 3)
        #expect(model.removedCount == 2)
        guard case .rows(let rows) = model.body else {
            Issue.record("Expected display rows")
            return
        }
        #expect(rows.map(\.id) == Array(0..<9))
        #expect(rows.map(\.kind) == [.hunkHeader, .context, .removed, .added, .added, .noNewline, .hunkHeader, .removed, .added])
        #expect(rows.map(\.marker) == ["", " ", "-", "+", "+", "", "", "-", "+"])
        #expect(rows.map(\.oldNumber) == [nil, 2, 3, nil, nil, nil, nil, 10, nil])
        #expect(rows.map(\.newNumber) == [nil, 2, nil, 3, 4, nil, nil, nil, 11])
        #expect(rows.map(\.text) == ["@@ -2,2 +2,3 @@", "context", "old", "new", "", "No newline at end of file", "@@ -10 +11 @@", "another", "replacement"])
        #expect(rows.map(\.accessibilityLabel) == [
            "Hunk @@ -2,2 +2,3 @@", "Line 2: context", "Removed line 3: old",
            "Added line 3: new", "Added line 4: blank", "No newline at end of file",
            "Hunk @@ -10 +11 @@", "Removed line 10: another", "Added line 11: replacement",
        ])
        #expect(model.hiddenNote == nil)
        #expect(model.warningNote == nil)
    }

    @Test func `cap includes headers and preserves full counts`() throws {
        for limit in [-1, 0, 4, 6, 7, 9, 10] {
            let model = DiffViewModel(row: try row(), files: DiffParser.parse(patch), lineLimit: limit)
            guard case .rows(let rows) = model.body else {
                Issue.record("Expected display rows")
                return
            }
            let visible = min(max(0, limit), 9)
            #expect(rows.count == visible)
            #expect(model.hiddenLineCount == 9 - visible)
            #expect(model.hiddenNote == (visible < 9 ? "\(9 - visible) more lines not shown" : nil))
            #expect(model.addedCount == 3)
            #expect(model.removedCount == 2)
        }
    }

    @Test func `empty diff and mode-only changes have distinct messages`() throws {
        let empty = DiffViewModel(row: try row(" M"), files: DiffParser.parse(""))
        #expect(empty.body == .empty("No differences"))
        #expect(empty.sectionLabel == "Unstaged changes")
        #expect(empty.addedCount == 0)
        #expect(empty.removedCount == 0)
        let mode = DiffParser.parse("""
            diff --git a/file b/file
            old mode 100644
            new mode 100755
            """)
        #expect(DiffViewModel(row: try row(), files: mode).body == .empty("Mode changed from 100644 to 100755"))
        let noHunks = DiffParser.parse("diff --git a/file b/file")
        #expect(DiffViewModel(row: try row(), files: noHunks).body == .empty("No differences"))
    }

    @Test func `binary messages depend on section`() throws {
        let files = DiffParser.parse("""
            diff --git a/file b/file
            Binary files a/file and b/file differ
            """)
        #expect(DiffViewModel(row: try row(), files: files).body == .binary("Binary file, not shown"))
        let untracked = DiffViewModel(row: try row("??"), files: files)
        #expect(untracked.body == .binary("Binary or large file, not shown"))
        #expect(untracked.sectionLabel == "Untracked file")
        #expect(untracked.hiddenLineCount == 0)
    }

    @Test func `parser warnings and first file are preserved`() throws {
        let parsed = DiffParser.parseWithWarnings(patch + "\ndiff --cc another")
        #expect(parsed.warnings.count == 1)
        let files = parsed.files + DiffParser.parse("diff --git a/other b/other")
        let model = DiffViewModel(row: try row("UU"), files: files, warningCount: parsed.warnings.count)
        #expect(model.sectionLabel == "Conflict")
        #expect(model.addedCount == 3)
        #expect(model.warningNote == "Part of this diff could not be read")
    }
}
