@testable import CafecitoCore
import Testing

@Suite("GitHead")
struct GitHeadTests {
    @Test(arguments: [
        ("ref: refs/heads/main\n", "main"),
        ("ref: refs/heads/feat/sidebar\n", "feat/sidebar"),
        ("ref:refs/heads/café\r\n", "café"),
    ])
    func `reads the branch name`(contents: String, name: String) {
        #expect(GitHead(headFile: contents) == .branch(name))
    }

    @Test(arguments: [40, 64])
    func `shortens a detached commit`(length: Int) {
        let commit = "abc1234" + String(repeating: "0", count: length - 7)

        #expect(GitHead(headFile: commit + "\n") == .detached(commit: "abc1234"))
    }

    @Test(arguments: [
        "",
        "abc1234",
        String(repeating: "z", count: 40),
        "ref: refs/heads/",
        "ref: refs/remotes/origin/main",
        "ref: refs/heads/.invalid",
        "ref: refs/heads/ma\u{202E}in",
        "ref: refs/heads/one\ntwo",
        "ref: refs/heads/" + String(repeating: "a", count: 256),
    ])
    func `refuses anything else`(contents: String) {
        guard case .unreadable = GitHead(headFile: contents) else {
            Issue.record("\(GitHead(headFile: contents)) should be unreadable")
            return
        }
    }

    @Test func `describes each case`() {
        #expect(GitHead.branch("main").label == "main")
        #expect(GitHead.branch("main").summary == "Git branch main")
        #expect(GitHead.detached(commit: "abc1234").label == "abc1234")
        #expect(GitHead.detached(commit: "abc1234").summary == "Detached HEAD at abc1234")
        #expect(GitHead.unreadable(reason: "No access").label == "Branch unreadable")
        #expect(GitHead.unreadable(reason: "No access").summary == "Branch unreadable. No access")
    }
}
