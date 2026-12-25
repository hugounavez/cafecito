import CafecitoCore
import Testing

struct MergeMessageTests {
    @Test func `extracts quoted merge name and rebase branch`() {
        for prefix in ["Merge branch", "Merge remote-tracking branch", "Merge tag", "Merge commit"] {
            #expect(MergeMessage.incomingName(from: "\(prefix) 'feature' into main\nbody") == "feature")
        }
        #expect(MergeMessage.incomingName(from: "custom\nMerge branch 'x'") == nil)
        #expect(RebaseHeadName.branch(from: "refs/heads/feature\n") == "feature")
        #expect(RebaseHeadName.branch(from: "detached HEAD") == nil)
        #expect(RebaseHeadName.branch(from: "refs/tags/v1") == nil)
    }
}
