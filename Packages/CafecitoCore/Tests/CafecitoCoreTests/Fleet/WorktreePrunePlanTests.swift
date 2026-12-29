import CafecitoCore
import Testing

struct WorktreePrunePlanTests {
    @Test func `parse and copy`() {
        let listing = WorktreePrunePlan.parse(output: "Removing worktrees/x: gitdir file points to non-existent location\n\nRemoving worktrees/y\n")
        #expect(listing.kind == .items([
            .init(name: "worktrees/x", reason: "gitdir file points to non-existent location"),
            .init(name: "worktrees/y", reason: ""),
        ]))
        #expect(WorktreePrunePlan.confirmation(for: listing).title == "Prune 2 stale worktree records?")
        #expect(WorktreePrunePlan.summary(of: listing) == "Pruned 2 stale worktree records.")
        let empty = WorktreePrunePlan.parse(output: " \n")
        #expect(empty.kind == .nothing)
        #expect(WorktreePrunePlan.summary(of: empty) == "Nothing was pruned.")
        #expect(WorktreePrunePlan.confirmation(for: empty).message.contains("Locked worktrees"))
        #expect(WorktreePrunePlan.parse(output: "Removing worktrees/x\n garbage").kind == .unparsed("Removing worktrees/x\n garbage"))
        #expect(!WorktreePrunePlan.canPrune(entries: []))
        #expect(WorktreePrunePlan.canPrune(entries: [.init(worktree: .init(path: "/gone", head: .detached), displayName: "gone", state: .missing)]))
    }
}
