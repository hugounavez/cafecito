import CafecitoCore
import Testing

struct ConflictSidesTests {
    @Test func `labels every operation and swaps only rebase`() {
        let cases: [(ConflictOperation, String, String, Bool)] = [
            (.merge(incoming: "feature"), "abc1234 (current)", "feature (incoming)", false),
            (.merge(incoming: nil), "abc1234 (current)", "Incoming changes", false),
            (.rebase(onto: "main", branch: "feature"), "main (upstream)", "feature (your commit)", true),
            (.rebase(onto: "main", branch: nil), "main (upstream)", "Your commit", true),
            (.cherryPick(commit: "abc"), "abc1234 (current)", "Cherry-picked abc", false),
            (.revert(commit: "abc"), "abc1234 (current)", "Reverting abc", false),
            (.stash, "Current changes", "Stashed changes", false),
            (.unknown, "Ours", "Theirs", false),
        ]
        for (operation, ours, theirs, swapped) in cases {
            #expect(ConflictSides.make(operation: operation, head: "abc1234") ==
                ConflictSides(ours: ours, theirs: theirs, swapped: swapped, operation: operation, head: "abc1234"))
        }
    }
}
