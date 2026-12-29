import CafecitoCore
import Foundation
import Testing

struct WorktreeRemovePlanTests {
    @Test func `card refusals`() {
        var entry = FleetEntry(
            worktree: .init(path: "/repo/topic", head: .bare, isLocked: true),
            displayName: "topic", isMain: true, tabs: [.init(id: UUID(), title: "Terminal", directory: "/repo/topic")],
            state: .missing,
        )
        #expect(WorktreeRemovePlan(entry: entry, isWriteRunning: true).refusal == .isMain)
        entry.isMain = false
        #expect(WorktreeRemovePlan(entry: entry, isWriteRunning: true).refusal == .isBare)
        entry = FleetEntry(worktree: .init(path: "/repo/topic", head: .detached, isLocked: true), displayName: "topic", tabs: entry.tabs, state: .missing)
        #expect(WorktreeRemovePlan(entry: entry, isWriteRunning: true).refusal == .hasOpenTabs(titles: ["Terminal"]))
        entry.tabs = []
        #expect(WorktreeRemovePlan(entry: entry, isWriteRunning: true).refusal == .isLocked(reason: nil))
        entry = FleetEntry(worktree: .init(path: "/repo/topic", head: .detached), displayName: "topic", state: .missing)
        #expect(WorktreeRemovePlan(entry: entry, isWriteRunning: true).refusal == .writeInProgress)
        #expect(WorktreeRemovePlan(entry: entry, isWriteRunning: false).refusal == .folderMissing)
        entry.state = .failed("error")
        #expect(WorktreeRemovePlan(entry: entry, isWriteRunning: false).refusal == .statusUnknown)
    }

    @Test func confirmations() throws {
        let plan = WorktreeRemovePlan(entry: .init(worktree: .init(path: "/repo/my topic", head: .branch("topic")), displayName: "topic", state: .loaded), isWriteRunning: false)
        let clean = WorktreeRemoveSnapshot(dirty: .init(), files: [])
        let dirty = WorktreeRemoveSnapshot(dirty: .init(unstaged: 1, changed: 1), files: ["file", "file"])
        let confirmation = try plan.confirmation(for: dirty).get()
        #expect(confirmation.level == .discard(changeCount: 1))
        #expect(confirmation.confirmTitle == "Remove and discard 1 uncommitted change")
        #expect(confirmation.message.contains("keeps the branch"))
        #expect(confirmation.message.contains("deletes the folder at /repo/my topic"))
        #expect(confirmation.requiresTypedName)
        #expect(confirmation.accepts(typedName: "  my topic\n"))
        #expect(!confirmation.accepts(typedName: "My topic"))
        #expect(!confirmation.accepts(typedName: ""))
        #expect(!confirmation.accepts(typedName: "topic"))
        #expect(!confirmation.isDestructiveDefault)
        #expect(plan.arguments(level: confirmation.level) == ["worktree", "remove", "--force", "--", "/repo/my topic"])
        #expect(try plan.confirmation(for: clean).get().level == .clean)
        #expect(plan.arguments(level: .clean) == ["worktree", "remove", "--", "/repo/my topic"])
        #expect(plan.isStale(shown: clean, fresh: dirty))
        #expect(!plan.isStale(shown: dirty, fresh: dirty))
        let many = WorktreeRemoveSnapshot(dirty: .init(staged: 2, unstaged: 1, untracked: 3, conflicted: 1, changed: 6), files: (0 ..< 12).map { "file\($0)" })
        let plural = try plan.confirmation(for: many).get()
        #expect(plural.confirmTitle == "Remove and discard 6 uncommitted changes")
        #expect(plural.message.contains("2 staged, 1 unstaged, 3 untracked, 1 conflicted"))
        #expect(plural.message.contains("and 2 more"))
        #expect(plural.message.contains("cannot be undone"))
        #expect(plan.isStale(shown: dirty, fresh: .init(dirty: dirty.dirty, files: ["other"])))
        #expect(plan.isStale(shown: dirty, fresh: .init(dirty: dirty.dirty, files: dirty.files, operation: "rebase")))
        #expect(WorktreeRemoveRefusal.hasOpenTabs(titles: ["a"]).message.contains("1 tab is open here"))
        #expect(WorktreeRemoveRefusal.hasOpenTabs(titles: ["a", "b", "c", "d"]).message.contains("a, b, c and 1 more"))
        #expect(plan.confirmation(for: .init(dirty: .init(), files: [], operation: "merge")) == .failure(.operationInProgress("merge")))
    }

    @Test func `ignored files and orphaned head need the typed name`() throws {
        let tree = Worktree(path: "/repo/loose", head: .detached)
        let plan = WorktreeRemovePlan(entry: .init(worktree: tree, displayName: "loose", state: .loaded), isWriteRunning: false)
        let clean = try plan.confirmation(for: .init(dirty: .init(), files: [], isDetached: true)).get()
        #expect(!clean.requiresTypedName)
        #expect(!clean.message.contains("keeps the branch"))
        let ignored = try plan.confirmation(for: .init(dirty: .init(), files: [], ignored: [".env"])).get()
        #expect(ignored.level == .clean)
        #expect(ignored.requiresTypedName)
        #expect(ignored.message.contains(".env"))
        let orphan = try plan.confirmation(for: .init(dirty: .init(), files: [], unreachableHead: "abc1234")).get()
        #expect(orphan.requiresTypedName)
        #expect(orphan.message.contains("abc1234"))
        #expect(plan.isStale(shown: .init(dirty: .init(), files: ["a"], stamps: ["a:1:1"]), fresh: .init(dirty: .init(), files: ["a"], stamps: ["a:2:1"])))
    }
}
