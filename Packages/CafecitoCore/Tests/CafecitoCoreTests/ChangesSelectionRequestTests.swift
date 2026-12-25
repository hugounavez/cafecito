import CafecitoCore
import Foundation
import Testing

@Suite("ChangesSelectionRequest")
struct ChangesSelectionRequestTests {
    private func model(_ status: String, rowLimit: Int = 2000) -> ChangesModel {
        ChangesModel(entries: StatusParser.parse(status), rowLimit: rowLimit)
    }

    private func request(_ path: String, _ section: ChangeSection = .unstaged) -> ChangesSelectionRequest {
        ChangesSelectionRequest(path: GitPath(path), preferredSection: section)
    }

    @Test func `prefers the unstaged row over the staged one`() {
        let outcome = request("Main.swift").outcome(in: model("MM Main.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .unstaged, gitPath: GitPath("Main.swift"))))
    }

    @Test func `falls back to staged then untracked then conflicts`() {
        #expect(request("a").outcome(in: model("M  a\0")) == .select(ChangeRowID(section: .staged, gitPath: GitPath("a"))))
        #expect(request("a").outcome(in: model("?? a\0")) == .select(ChangeRowID(section: .untracked, gitPath: GitPath("a"))))
        #expect(request("a").outcome(in: model("UU a\0")) == .select(ChangeRowID(section: .conflicts, gitPath: GitPath("a"))))
    }

    @Test func `the preferred section wins when present`() {
        let outcome = request("Main.swift", .staged).outcome(in: model("MM Main.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .staged, gitPath: GitPath("Main.swift"))))
    }

    @Test func `a file without changes reports a clear message`() {
        let outcome = request("Sources/Main.swift").outcome(in: model("M  Other.swift\0"))
        #expect(outcome == .noChange(path: "Sources/Main.swift", mayBeHidden: false))
        #expect(outcome.message == "Main.swift has no uncommitted changes (it may be committed or reverted)")
        #expect(outcome.detail == "Sources/Main.swift")
    }

    @Test func `an empty change list reports no changes`() {
        #expect(request("a").outcome(in: model("")) == .noChange(path: "a", mayBeHidden: false))
    }

    @Test func `a cut-off list says the file may be hidden`() {
        let outcome = request("z").outcome(in: model(" M a\0 M b\0", rowLimit: 1))
        #expect(outcome == .noChange(path: "z", mayBeHidden: true))
        #expect(outcome.detail?.contains("may be among the changes not shown") == true)
    }

    @Test func `matches a deleted file`() {
        #expect(request("gone.swift").outcome(in: model(" D gone.swift\0")) == .select(ChangeRowID(section: .unstaged, gitPath: GitPath("gone.swift"))))
    }

    @Test func `a file inside a new untracked folder selects the folder row`() {
        let outcome = request("NewDir/Sub/File.swift").outcome(in: model("?? NewDir/\0"))
        #expect(outcome == .select(ChangeRowID(section: .untracked, gitPath: GitPath("NewDir/"))))
        #expect(request("NewDirX/a").outcome(in: model("?? NewDir/\0")) == .noChange(path: "NewDirX/a", mayBeHidden: false))
    }

    @Test func `a cut-off list gives an inconclusive message`() {
        let outcome = request("z").outcome(in: model(" M a\0 M b\0", rowLimit: 1))
        #expect(outcome.message == "z was not found in the changes shown (the list is cut off)")
    }

    @Test func `a cut-off list skips the case-insensitive fallback`() {
        let outcome = request("main.swift").outcome(in: model(" M Main.swift\0 M other\0", rowLimit: 1))
        #expect(outcome == .noChange(path: "main.swift", mayBeHidden: true))
    }

    @Test func `invalid utf8 paths never match case-insensitively`() {
        let bad = GitPath(bytes: [0x61, 0xFF])
        let outcome = ChangesSelectionRequest(path: bad).outcome(in: model(" M a\u{FFFD}\0"))
        #expect(outcome == .noChange(path: bad.display, mayBeHidden: false))
    }

    @Test func `matches the old path of a rename`() {
        let outcome = request("old.swift").outcome(in: model("R  new.swift\0old.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .staged, gitPath: GitPath("new.swift"))))
    }

    @Test func `a direct match beats a rename source`() {
        let outcome = request("a").outcome(in: model("R  b\0a\0 M a\0"))
        #expect(outcome == .select(ChangeRowID(section: .unstaged, gitPath: GitPath("a"))))
    }

    @Test func `exact bytes beat a case-insensitive match`() {
        let outcome = request("main.swift").outcome(in: model(" M Main.swift\0 M main.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .unstaged, gitPath: GitPath("main.swift"))))
    }

    @Test func `falls back to a unique case-insensitive match`() {
        let outcome = request("main.swift").outcome(in: model(" M Main.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .unstaged, gitPath: GitPath("Main.swift"))))
    }

    @Test func `an ambiguous case-insensitive match selects nothing`() {
        let outcome = request("MAIN.swift").outcome(in: model(" M Main.swift\0 M main.swift\0"))
        #expect(outcome == .noChange(path: "MAIN.swift", mayBeHidden: false))
    }

    @Test func `the same file staged and unstaged is one unique file`() {
        let outcome = request("MAIN.swift", .staged).outcome(in: model("MM Main.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .staged, gitPath: GitPath("Main.swift"))))
    }

    @Test func `matches decomposed unicode names`() {
        let outcome = request("cafe\u{301}.swift").outcome(in: model(" M caf\u{E9}.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .unstaged, gitPath: GitPath("caf\u{E9}.swift"))))
    }

    @Test func `spaces and newlines in names match exactly`() {
        let name = "My Dir/a\nb c.swift"
        let outcome = request(name).outcome(in: model(" M My Dir/a\nb c.swift\0"))
        #expect(outcome == .select(ChangeRowID(section: .unstaged, gitPath: GitPath(name))))
    }
}

@Suite("PendingChangesRequest")
struct PendingChangesRequestTests {
    private let folder = URL(filePath: "/repo", directoryHint: .isDirectory)
    private let other = URL(filePath: "/other", directoryHint: .isDirectory)
    private let model = ChangesModel(entries: StatusParser.parse(" M a\0"))
    private let request = ChangesSelectionRequest(path: GitPath("a"))

    @Test func `a request is applied once when its folder loads`() {
        var pending = PendingChangesRequest()
        pending.submit(request, folder: folder)
        #expect(pending.isPending)
        #expect(pending.consume(for: folder, model: model) == .select(ChangeRowID(section: .unstaged, gitPath: GitPath("a"))))
        #expect(!pending.isPending)
        #expect(pending.consume(for: folder, model: model) == nil)
    }

    @Test func `a load of another folder leaves the request alone and a folder change clears it`() {
        var pending = PendingChangesRequest()
        pending.submit(request, folder: folder)
        #expect(pending.consume(for: other, model: model) == nil)
        #expect(pending.isPending)
        pending.folderChanged(to: folder)
        #expect(pending.isPending)
        pending.folderChanged(to: other)
        #expect(!pending.isPending)
        #expect(pending.consume(for: folder, model: model) == nil)
    }

    @Test func `no folder clears the request`() {
        var pending = PendingChangesRequest()
        pending.submit(request, folder: folder)
        pending.folderChanged(to: nil)
        #expect(!pending.isPending)
    }

    @Test func `a user selection cancels the request`() {
        var pending = PendingChangesRequest()
        pending.submit(request, folder: folder)
        pending.cancel()
        #expect(pending.consume(for: folder, model: model) == nil)
    }

    @Test func `a newer request replaces the older one`() {
        var pending = PendingChangesRequest()
        pending.submit(request, folder: folder)
        pending.submit(ChangesSelectionRequest(path: GitPath("zzz")), folder: folder)
        #expect(pending.consume(for: folder, model: model) == .noChange(path: "zzz", mayBeHidden: false))
    }
}
