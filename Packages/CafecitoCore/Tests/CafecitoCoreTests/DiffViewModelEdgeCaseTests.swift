import CafecitoCore
import Testing

struct DiffViewModelEdgeCaseTests {
    private let patch = """
        diff --git a/small.txt b/small.txt
        --- a/small.txt
        +++ b/small.txt
        @@ -1,2 +1,2 @@
         keep
        -old
        +new
        """

    private func row(_ status: String = "M ") throws -> ChangeRow {
        try #require(ChangesModel(entries: StatusParser.parse("\(status) file\0")).sections.first?.rows.first)
    }

    @Test func `line limit zero shows no rows and hides every line`() throws {
        let model = DiffViewModel(row: try row(), files: DiffParser.parse(patch), lineLimit: 0)
        guard case .rows(let rows) = model.body else {
            Issue.record("Expected display rows")
            return
        }
        #expect(rows.isEmpty)
        // One hunk header plus three body lines, none of them shown.
        #expect(model.hiddenLineCount == 4)
    }

    @Test func `line limit equal to the total shows no hidden note`() throws {
        let model = DiffViewModel(row: try row(), files: DiffParser.parse(patch), lineLimit: 4)
        guard case .rows(let rows) = model.body else {
            Issue.record("Expected display rows")
            return
        }
        #expect(rows.count == 4)
        #expect(model.hiddenLineCount == 0)
        #expect(model.hiddenNote == nil)
    }

    @Test func `added blank line is announced as blank`() throws {
        let files = DiffParser.parse("""
            diff --git a/blank.txt b/blank.txt
            --- a/blank.txt
            +++ b/blank.txt
            @@ -1 +1,2 @@
             text
            +
            """)
        let model = DiffViewModel(row: try row(), files: files)
        guard case .rows(let rows) = model.body else {
            Issue.record("Expected display rows")
            return
        }
        #expect(rows.last?.kind == .added)
        #expect(rows.last?.text == "")
        #expect(rows.last?.accessibilityLabel == "Added line 2: blank")
    }

    @Test func `context removed and added rows keep their markers`() throws {
        let model = DiffViewModel(row: try row(), files: DiffParser.parse(patch))
        guard case .rows(let rows) = model.body else {
            Issue.record("Expected display rows")
            return
        }
        #expect(rows.map(\.marker) == ["", " ", "-", "+"])
    }

    @Test func `deleted file diff counts only removed lines`() throws {
        let files = DiffParser.parse("""
            diff --git a/gone.txt b/gone.txt
            deleted file mode 100644
            --- a/gone.txt
            +++ /dev/null
            @@ -1,2 +0,0 @@
            -line one
            -line two
            """)
        let model = DiffViewModel(row: try row("D "), files: files)
        #expect(model.addedCount == 0)
        #expect(model.removedCount == 2)
    }

    @Test func `row lookup returns existing ids and nil for missing ones`() throws {
        let model = ChangesModel(entries: StatusParser.parse("M  file\0"))
        let found = try #require(model.row(for: ChangeRowID(section: .staged, gitPath: GitPath("file"))))
        #expect(found.section == .staged)
        #expect(found.gitPath == GitPath("file"))
        #expect(model.row(for: ChangeRowID(section: .unstaged, gitPath: GitPath("file"))) == nil)
        #expect(model.row(for: ChangeRowID(section: .staged, gitPath: GitPath("other"))) == nil)
    }

    @Test func `section labels match the row section`() throws {
        let files = DiffParser.parse(patch)
        #expect(DiffViewModel(row: try row("M "), files: files).sectionLabel == "Staged changes")
        #expect(DiffViewModel(row: try row(" M"), files: files).sectionLabel == "Unstaged changes")
        #expect(DiffViewModel(row: try row("??"), files: files).sectionLabel == "Untracked file")
    }

    @Test func `matching file wins over an unrelated first file`() throws {
        let files = DiffParser.parse(patch) + DiffParser.parse("""
            diff --git a/file b/file
            --- a/file
            +++ b/file
            @@ -0,0 +1,2 @@
            +one
            +two
            """)
        let selected = try row()
        let model = DiffViewModel(row: selected, files: files)
        #expect(model.addedCount == 2)
        #expect(model.removedCount == 0)
        #expect(model.warningNote == "Git reported more than one change for this path; showing the best match")
        #expect(DiffViewModel(row: selected, files: files, warningCount: 1).warningNote == "Part of this diff could not be read")
        let renamed = try #require(ChangesModel(entries: StatusParser.parse("R  new\0file\0")).sections.first?.rows.first)
        #expect(DiffViewModel(row: renamed, files: files).addedCount == 2)
        let unrelated = try #require(ChangesModel(entries: StatusParser.parse("M  unrelated\0")).sections.first?.rows.first)
        #expect(DiffViewModel(row: unrelated, files: files).addedCount == 1)
    }

    @Test func `copy destination wins over source modification`() throws {
        let files = DiffParser.parse("""
            diff --git a/source b/source
            --- a/source
            +++ b/source
            @@ -1 +1 @@
            -old
            +new
            diff --git a/source b/copy
            similarity index 100%
            copy from source
            copy to copy
            """)
        #expect(files.count == 2)
        let copied = try #require(ChangesModel(entries: StatusParser.parse("C  copy\0source\0")).sections.first?.rows.first)
        let model = DiffViewModel(row: copied, files: files)
        #expect(model.kindLabel == "Copied (100% similarity)")
        #expect(model.addedCount == 0)
        #expect(model.removedCount == 0)
        #expect(model.body == .empty("No differences"))
    }

    @Test func `long line text is truncated but headers are preserved`() throws {
        let exact = String(repeating: "é", count: 2000)
        let long = exact + "extra"
        let header = "@@ -1 +1 @@ " + long
        let files = DiffParser.parse("""
            diff --git a/file b/file
            --- a/file
            +++ b/file
            \(header)
            -\(exact)
            +\(long)
            """)
        let model = DiffViewModel(row: try row(), files: files)
        guard case .rows(let rows) = model.body else {
            Issue.record("Expected display rows")
            return
        }
        #expect(rows.map(\.text) == [header, exact, exact + "… (line truncated)"])
        #expect(rows.last?.accessibilityLabel == "Added line 1: " + exact + "… (line truncated)")
    }

    @Test func `empty untracked file has its own message`() throws {
        let model = DiffViewModel(row: try row("??"), files: [])
        #expect(model.body == .empty("Empty file"))
    }
}
