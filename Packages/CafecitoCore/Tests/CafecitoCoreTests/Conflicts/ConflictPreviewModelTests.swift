import CafecitoCore
import Testing

struct ConflictPreviewModelTests {
    private static let flags = ConflictTextFlags(isLossy: false, usesCRLF: false, endsWithNewline: true)

    private func text(_ value: String, _ flags: ConflictTextFlags = flags) -> ConflictVersion {
        ConflictVersion(mode: "100644", objectID: "abc", content: .text(value, flags))
    }

    private func version(_ content: ConflictContent, mode: String? = "100644") -> ConflictVersion {
        ConflictVersion(mode: mode, objectID: "abc", content: content)
    }

    private func make(kind: ConflictKind = .bothModified, base: ConflictVersion, ours: ConflictVersion, theirs: ConflictVersion,
                      workingTree: ConflictContent = .absent, operation: ConflictOperation = .merge(incoming: "feature"),
                      path: String = "Sources/Main.swift", lineLimit: Int = 5000, diffCellLimit: Int = LineDiff.defaultCellLimit) -> ConflictPreviewModel
    {
        ConflictPreviewModel(
            versions: ConflictVersions(path: GitPath(path), kind: kind, base: base, ours: ours, theirs: theirs,
                                       sides: .make(operation: operation, head: "main"), workingTree: workingTree),
            lineLimit: lineLimit, diffCellLimit: diffCellLimit,
        )
    }

    private func lines(_ pane: ConflictPreviewModel.Pane?) -> [ConflictPreviewModel.Line] {
        guard case let .lines(lines)? = pane?.body else { return [] }
        return lines
    }

    private func message(_ pane: ConflictPreviewModel.Pane?) -> String? {
        guard case let .message(message)? = pane?.body else { return nil }
        return message
    }

    @Test(arguments: [
        (ConflictKind.bothModified, "Both modified"), (.bothAdded, "Both added"), (.bothDeleted, "Both deleted"),
        (.addedByUs, "Added by us"), (.addedByThem, "Added by them"),
        (.deletedByUs, "Deleted by us, modified by them"), (.deletedByThem, "Modified by us, deleted by them"),
    ])
    func `describes every conflict kind`(kind: ConflictKind, title: String) {
        #expect(make(kind: kind, base: text("a\n"), ours: text("a\n"), theirs: text("a\n")).kindTitle == title)
    }

    @Test func `explains each operation`() {
        let cases: [(ConflictOperation, String)] = [
            (.merge(incoming: "feature/x"), "Merging feature/x into main"),
            (.merge(incoming: nil), "Merging into main"),
            (.rebase(onto: "main", branch: "feature"), "Rebasing feature onto main"),
            (.rebase(onto: "main", branch: nil), "Rebasing: your commit onto main"),
            (.cherryPick(commit: "abc"), "Cherry-picking abc onto main"),
            (.revert(commit: "abc"), "Reverting abc on main"),
            (.stash, "Applying a stash"),
            (.unknown, "The operation in progress was not detected"),
        ]
        for (operation, title) in cases {
            let model = make(base: .absent, ours: .absent, theirs: .absent, operation: operation)
            #expect(model.operationTitle == title)
            #expect((model.operationDetail == nil) == (operation == .unknown))
        }
    }

    @Test func `explains the rebase swap in plain words`() throws {
        let model = make(base: text("a\n"), ours: text("a\n"), theirs: text("a\n"),
                         operation: .rebase(onto: "main", branch: "feature"))
        let detail = try #require(model.operationDetail)
        #expect(detail.contains("sides are swapped"))
        #expect(detail.contains("Ours is main"))
        #expect(detail.contains("Theirs is your own commit"))
        #expect(model.pane(.ours)?.title == "Ours (main (upstream))")
        #expect(model.pane(.theirs)?.title == "Theirs (feature (your commit))")
    }

    @Test func `titles panes with side labels and adds the working tree only when present`() {
        var model = make(base: text("a\n"), ours: text("a\n"), theirs: text("a\n"))
        #expect(model.panes.map(\.id) == [.ours, .theirs, .base])
        #expect(model.pane(.ours)?.title == "Ours (main (current))")
        #expect(model.pane(.theirs)?.title == "Theirs (feature (incoming))")
        #expect(model.pane(.base)?.title == "Base")
        model = make(base: text("a\n"), ours: text("a\n"), theirs: text("a\n"), workingTree: .text("<<<<<<<\n", Self.flags))
        #expect(model.pane(.workingTree)?.title == "Working tree (with markers)")
        #expect(model.defaultPane == .ours)
    }

    @Test func `numbers lines and labels panes for VoiceOver`() throws {
        let model = make(base: text("a\n"), ours: text("a\nb\nc\n"), theirs: text("a\n"))
        let ours = try #require(model.pane(.ours))
        #expect(lines(ours).map(\.number) == [1, 2, 3])
        #expect(lines(ours).map(\.text) == ["a", "b", "c"])
        #expect(ours.accessibilityLabel == "Ours, Main.swift, 3 lines")
        #expect(model.pane(.theirs)?.accessibilityLabel == "Theirs, Main.swift, 1 line")
        #expect(model.path == "Sources/Main.swift")
    }

    @Test func `marks lines that are not in the base with a plus and spoken label`() {
        let model = make(base: text("a\nb\nc\n"), ours: text("a\nX\nc\n"), theirs: text("a\nb\nc\nd\n"))
        let ours = lines(model.pane(.ours))
        #expect(ours.map(\.marker) == [" ", "+", " "])
        #expect(ours[1].accessibilityLabel == "Line 2, not in the common ancestor: X")
        #expect(ours[0].accessibilityLabel == "Line 1: a")
        #expect(lines(model.pane(.theirs)).map(\.marker) == [" ", " ", " ", "+"])
        #expect(lines(model.pane(.base)).allSatisfy { $0.marker == " " })
        #expect(model.pane(.ours)?.notes.contains { $0.contains("1 lines not in the common ancestor; 1 ancestor lines") } == true)
    }

    @Test func `skips the comparison with a note when the files are too large or the base is not text`() {
        let tooBig = make(base: text("a\nb\nc\n"), ours: text("x\ny\nz\n"), theirs: text("a\n"), diffCellLimit: 4)
        #expect(lines(tooBig.pane(.ours)).allSatisfy { $0.marker == " " })
        #expect(tooBig.pane(.ours)?.notes.contains { $0.contains("skipped") } == true)
        let noBase = make(kind: .bothAdded, base: .absent, ours: text("a\n"), theirs: text("b\n"))
        #expect(lines(noBase.pane(.ours)).allSatisfy { $0.marker == " " })
        #expect(noBase.pane(.ours)?.notes.contains { $0.contains("no common ancestor") } == true)
        let binaryBase = make(base: version(.binary(size: 3)), ours: text("a\n"), theirs: text("b\n"))
        #expect(binaryBase.pane(.ours)?.notes.contains { $0.contains("not a text file") } == true)
    }

    @Test func `shows absent versions with side specific messages`() {
        let deletedByUs = make(kind: .deletedByUs, base: text("a\n"), ours: .absent, theirs: text("b\n"))
        #expect(message(deletedByUs.pane(.ours)) == "This side deleted the file.")
        #expect(deletedByUs.pane(.ours)?.accessibilityLabel == "Ours, Main.swift, This side deleted the file.")
        let added = make(kind: .addedByThem, base: .absent, ours: .absent, theirs: text("b\n"))
        #expect(message(added.pane(.ours)) == "This side does not have this file.")
        #expect(message(added.pane(.base)) == "Not present in the common ancestor.")
    }

    @Test func `describes binary, large, symlink, submodule and unreadable versions`() {
        let model = make(base: version(.binary(size: 1536)), ours: version(.tooLarge(size: 3 * 1024 * 1024)),
                         theirs: version(.symlink(target: "../target"), mode: "120000"),
                         workingTree: .unreadable("permission denied"))
        #expect(message(model.pane(.base)) == "Binary file (1.5 KB)")
        #expect(message(model.pane(.ours)) == "Too large to preview (3.0 MB)")
        #expect(message(model.pane(.theirs)) == "Symbolic link to ../target")
        #expect(message(model.pane(.workingTree)) == "Could not read this version: permission denied")
        let submodule = make(base: version(.submodule(objectID: "deadbeef"), mode: "160000"), ours: .absent, theirs: .absent)
        #expect(message(submodule.pane(.base)) == "Submodule at deadbeef")
        #expect(make(base: version(.binary(size: 1)), ours: .absent, theirs: .absent).pane(.base)?.accessibilityLabel
            == "Base, Main.swift, binary file")
    }

    @Test func `formats sizes`() {
        #expect(ConflictPreviewModel.sizeText(0) == "0 bytes")
        #expect(ConflictPreviewModel.sizeText(1) == "1 byte")
        #expect(ConflictPreviewModel.sizeText(1023) == "1023 bytes")
        #expect(ConflictPreviewModel.sizeText(1024) == "1.0 KB")
    }

    @Test func `handles empty files and a missing final newline`() {
        let empty = ConflictTextFlags(isLossy: false, usesCRLF: false, endsWithNewline: false)
        let model = make(base: text("", empty), ours: text("a\nb", empty), theirs: text("\n"))
        #expect(message(model.pane(.base)) == "Empty file")
        #expect(model.pane(.base)?.accessibilityLabel == "Base, Main.swift, empty file")
        #expect(lines(model.pane(.ours)).map(\.text) == ["a", "b"])
        #expect(model.pane(.ours)?.notes.contains("No newline at end of file.") == true)
        #expect(lines(model.pane(.theirs)).map(\.text) == [""])
        #expect(lines(model.pane(.theirs)).first?.accessibilityLabel.hasSuffix("blank") == true)
    }

    @Test func `strips CRLF endings and flags them`() {
        let crlf = ConflictTextFlags(isLossy: false, usesCRLF: true, endsWithNewline: true)
        let model = make(base: text("a\r\nb\r\n", crlf), ours: text("a\r\nb\r\n", crlf), theirs: text("a\r\nb\r\n", crlf))
        #expect(lines(model.pane(.ours)).map(\.text) == ["a", "b"])
        #expect(model.pane(.ours)?.notes.contains("Uses Windows line endings (CRLF).") == true)
        #expect(lines(model.pane(.ours)).allSatisfy { $0.marker == " " })
    }

    @Test func `flags lossy decoding`() {
        let lossy = ConflictTextFlags(isLossy: true, usesCRLF: false, endsWithNewline: true)
        let model = make(base: text("a\n"), ours: text("a\u{FFFD}\n", lossy), theirs: text("a\n"))
        #expect(model.pane(.ours)?.notes.contains { $0.contains("not valid UTF-8") } == true)
        #expect(model.pane(.theirs)?.notes.contains { $0.contains("not valid UTF-8") } != true)
    }

    @Test func `caps long files and long lines`() {
        let big = (1 ... 12).map { "line \($0)\n" }.joined()
        let model = make(base: text(big), ours: text(big), theirs: text(big), lineLimit: 5)
        #expect(lines(model.pane(.ours)).count == 5)
        #expect(model.pane(.ours)?.hiddenNote == "7 more lines not shown")
        #expect(model.pane(.ours)?.accessibilityLabel == "Ours, Main.swift, 12 lines")
        let long = make(base: text("a\n"), ours: text(String(repeating: "x", count: 2500) + "\n"), theirs: text("a\n"))
        #expect(lines(long.pane(.ours)).first?.text.hasSuffix("… (line truncated)") == true)
        let exact = make(base: text(big), ours: text(big), theirs: text(big), lineLimit: 12)
        #expect(exact.pane(.ours)?.hiddenNote == nil)
    }

    @Test func `surfaces mode differences`() {
        let model = make(base: version(.text("a\n", Self.flags), mode: "100644"), ours: version(.text("a\n", Self.flags), mode: "100755"),
                         theirs: .absent)
        #expect(model.modeNote == "File mode differs: base 100644, ours 100755, theirs none.")
        #expect(model.pane(.ours)?.notes.contains("Mode 100755 (executable)") == true)
        let same = make(base: text("a\n"), ours: text("a\n"), theirs: text("a\n"))
        #expect(same.modeNote == nil)
    }

    @Test func `states the read-only hint`() {
        #expect(ConflictPreviewModel.readOnlyHint.contains("git status"))
        #expect(ConflictPreviewModel.readOnlyHint.contains("Read-only"))
    }
}
