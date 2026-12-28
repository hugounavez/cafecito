import CafecitoCore
import Testing

struct MergeMessageExtraTests {
    @Test func `extracts branch with slash and dash`() {
        #expect(MergeMessage.incomingName(from: "Merge branch 'a/b-c'") == "a/b-c")
    }

    @Test func `extracts branch from remote merge`() {
        #expect(MergeMessage.incomingName(from: "Merge branch 'x' of github.com:o/r into main") == "x")
    }

    @Test func `pull request merge returns nil`() {
        #expect(MergeMessage.incomingName(from: "Merge pull request #5 from o/x") == nil)
    }

    @Test func `empty string returns nil`() {
        #expect(MergeMessage.incomingName(from: "") == nil)
    }

    @Test func `empty quoted name returns nil`() {
        #expect(MergeMessage.incomingName(from: "Merge branch ''") == nil)
    }

    @Test func `unterminated quote returns nil`() {
        #expect(MergeMessage.incomingName(from: "Merge branch 'unterminated") == nil)
    }

    @Test func `unicode name with trailing body`() {
        #expect(MergeMessage.incomingName(from: "Merge branch 'é ü'\n\nConflicts:") == "é ü")
    }

    @Test func `tag merge returns tag name`() {
        #expect(MergeMessage.incomingName(from: "Merge tag 'v1.0'") == "v1.0")
    }
}
