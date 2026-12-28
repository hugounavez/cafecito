@testable import CafecitoCore
import Foundation
import Testing

@Suite("CheckpointParser")
struct CheckpointParserTests {
    private let sha = String(repeating: "a", count: 40)
    private let tagSha = String(repeating: "b", count: 40)

    private func record(
        ref: String = "refs/tags/cafecito/checkpoint/20231114-221320-fix",
        type: String = "tag",
        object: String? = nil,
        targetType: String = "commit",
        target: String? = nil,
        seconds: String = "1700000000",
        contents: String,
    ) -> String {
        let fields = [ref, type, object ?? tagSha, type == "tag" ? targetType : "", type == "tag" ? (target ?? sha) : "", seconds, contents]
        return fields.joined(separator: "\u{1f}") + "\u{1e}\n"
    }

    @Test func `parses a checkpoint created by Cafecito`() throws {
        let message = CheckpointNaming.message(label: "Before the agent", branch: "feat/x")
        let list = CheckpointParser.parse(record(contents: message + "\n"))

        let checkpoint = try #require(list.checkpoints.first)
        #expect(checkpoint.label == "Before the agent")
        #expect(checkpoint.branch == "feat/x")
        #expect(checkpoint.commit == sha)
        #expect(checkpoint.shortCommit == "aaaaaaa")
        #expect(checkpoint.origin == .cafecito)
        #expect(checkpoint.createdAt == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(list.skippedCount == 0)
    }

    @Test func `a detached checkpoint has no branch`() throws {
        let list = CheckpointParser.parse(record(contents: CheckpointNaming.message(label: "Detached", branch: nil)))

        let checkpoint = try #require(list.checkpoints.first)
        #expect(checkpoint.branch == nil)
        #expect(checkpoint.branchText == "on a detached HEAD")
    }

    @Test func `keeps unicode and delimiter characters inside the message`() throws {
        let message = "Café \u{1f} 日本語 \u{1f}x\n\nCafecito-Checkpoint: 1\nCafecito-Branch: ünï"
        let list = CheckpointParser.parse(record(contents: message))

        let checkpoint = try #require(list.checkpoints.first)
        #expect(checkpoint.label.hasPrefix("Café"))
        #expect(checkpoint.branch == "ünï")
        #expect(checkpoint.origin == .cafecito)
    }

    @Test func `a body with newlines and no trailer is a foreign tag with a note`() throws {
        let list = CheckpointParser.parse(record(contents: "Subject line\ncontinues\n\nBody\n\nMore body\n"))

        let checkpoint = try #require(list.checkpoints.first)
        #expect(checkpoint.label == "Subject line continues")
        #expect(checkpoint.note != nil)
    }

    @Test func `a trailer typed into the label paragraph is not trusted`() throws {
        let list = CheckpointParser.parse(record(contents: "Cafecito-Checkpoint: 1\nCafecito-Branch: main"))

        #expect(list.checkpoints.first?.origin != .cafecito)
    }

    @Test func `an unknown trailer version is shown with a note`() throws {
        let list = CheckpointParser.parse(record(contents: "Label\n\nCafecito-Checkpoint: 2"))

        #expect(list.checkpoints.first?.note != nil)
    }

    @Test func `a lightweight tag is listed with a note and its name as label`() throws {
        let list = CheckpointParser.parse(record(
            ref: "refs/tags/cafecito/checkpoint/mine", type: "commit", object: sha, contents: "Some commit subject\n",
        ))

        let checkpoint = try #require(list.checkpoints.first)
        #expect(checkpoint.label == "mine")
        #expect(checkpoint.commit == sha)
        #expect(checkpoint.note?.contains("Lightweight") == true)
    }

    @Test func `an empty message falls back to the tag name`() throws {
        let list = CheckpointParser.parse(record(contents: ""))

        #expect(list.checkpoints.first?.label == "20231114-221320-fix")
    }

    @Test func `tags that do not point at commits or are malformed are skipped and counted`() {
        let output = record(targetType: "tree", contents: "x")
            + record(ref: "refs/tags/other/20231114", contents: "x")
            + record(seconds: "soon", contents: "x")
            + "garbage\u{1e}\n"
            + record(contents: CheckpointNaming.message(label: "ok", branch: nil))
        let list = CheckpointParser.parse(output)

        #expect(list.checkpoints.map(\.label) == ["ok"])
        #expect(list.skippedCount == 4)
        #expect(list.note?.contains("4 tags") == true)
    }

    @Test func `the list is capped and says so`() {
        let output = (0..<5).map { record(ref: "refs/tags/cafecito/checkpoint/\($0)", contents: "L\($0)\n\nCafecito-Checkpoint: 1") }.joined()
        let list = CheckpointParser.parse(output, limit: 3)

        #expect(list.checkpoints.count == 3)
        #expect(list.hasMore)
        #expect(list.note?.contains("newest 200") == true)
    }

    @Test func `skipped records still count towards the cap note`() {
        let bad = (0..<2).map { _ in "garbage\u{1e}\n" }.joined()
        let good = (0..<3).map { record(ref: "refs/tags/cafecito/checkpoint/\($0)", contents: "L\n\nCafecito-Checkpoint: 1") }.joined()
        let list = CheckpointParser.parse(bad + good, limit: 3)

        #expect(list.hasMore)
        #expect(list.skippedCount == 2)
    }

    @Test func `emoji joiners survive and bidi controls are dropped from labels`() {
        #expect(CheckpointNaming.normalizedLabel("👨\u{200D}👩\u{200D}👧 \u{202E}ok") == "👨\u{200D}👩\u{200D}👧 ok")
    }

    @Test func `a foreign label is normalized and a malformed commit id is skipped`() {
        let long = String(repeating: "x", count: 300)
        let list = CheckpointParser.parse(record(contents: "\u{202E}\(long)") + record(object: "nothex", target: "nothex", contents: "y"))

        #expect(list.checkpoints.first?.label.count == CheckpointNaming.maxLabelLength)
        #expect(list.skippedCount == 1)
    }

    @Test func `empty output is an empty list`() {
        #expect(CheckpointParser.parse("") == CheckpointList(checkpoints: [], hasMore: false, skippedCount: 0))
    }

    @Test func `the message puts the label first and never a leading dash in the tag name`() {
        let name = CheckpointNaming.tagName(label: "--force -d", at: Date(timeIntervalSince1970: 1_700_000_000))

        #expect(name == "cafecito/checkpoint/20231114-221320-force-d")
        #expect(CheckpointNaming.message(label: "--force", branch: "main")
            == "--force\n\nCafecito-Checkpoint: 1\nCafecito-Branch: main")
    }

    @Test func `reach text describes the checkpoint position`() {
        var checkpoint = Checkpoint(refName: "r", label: "l", createdAt: .now, commit: sha, branch: nil, origin: .cafecito)
        #expect(checkpoint.reachText == "Not in the current history")
        checkpoint.isAncestorOfHead = true
        #expect(checkpoint.reachText == "In the current history")
        checkpoint.commitsAhead = 0
        #expect(checkpoint.reachText == "At the current commit")
        checkpoint.commitsAhead = 3
        #expect(checkpoint.reachText == "3 commits behind HEAD")
    }

    @Test func `identity problems are recognised from git messages`() {
        #expect(CheckpointError.isIdentityProblem("*** Please tell me who you are."))
        #expect(CheckpointError.isIdentityProblem("fatal: no email was given and auto-detection is disabled"))
        #expect(!CheckpointError.isIdentityProblem("fatal: tag 'x' already exists"))
        #expect(CheckpointError.identityMissing(gitMessage: "fatal: empty ident name").message.contains("git config user.name"))
    }
}
