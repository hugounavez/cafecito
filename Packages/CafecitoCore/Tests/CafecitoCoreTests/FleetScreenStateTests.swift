@testable import CafecitoCore
import Foundation
import Testing

struct FleetScreenStateTests {
    private func entry(_ path: String, state: FleetLoadState = .loading, dirty: DirtyCounts? = nil) -> FleetEntry {
        FleetEntry(worktree: Worktree(path: path, head: .branch("main")), displayName: path, state: state, dirty: dirty)
    }

    @Test func `listing shows placeholders and each entry fills in its card`() {
        var state = FleetScreenState.loading
        state = state.applying(.listed(entries: [entry("/a"), entry("/b")], hiddenCount: 3))
        #expect(state.entries.map(\.state) == [.loading, .loading])
        state = state.applying(.entry(entry("/b", state: .loaded, dirty: DirtyCounts(changed: 2))))
        #expect(state.entries.map(\.state) == [.loading, .loaded])
        #expect(state == .loaded(entries: state.entries, hiddenCount: 3))
    }

    @Test func `an entry for an unknown worktree is ignored`() {
        let state = FleetScreenState.loaded(entries: [entry("/a")], hiddenCount: 0)
        #expect(state.applying(.entry(entry("/z", state: .loaded))) == state)
        #expect(FleetScreenState.loading.applying(.entry(entry("/a", state: .loaded))) == .loading)
    }

    @Test func `a refresh keeps the earlier details until the fresh entry arrives`() {
        let old = entry("/a", state: .loaded, dirty: DirtyCounts(unstaged: 1, changed: 1))
        var fresh = entry("/a")
        fresh.isCurrent = true
        let state = FleetScreenState.loaded(entries: [old], hiddenCount: 0)
            .applying(.listed(entries: [fresh, entry("/new")], hiddenCount: 0))
        #expect(state.entries[0].state == .loaded)
        #expect(state.entries[0].dirty?.changed == 1)
        #expect(state.entries[0].isCurrent)
        #expect(state.entries[1].state == .loading)
    }

    @Test func `a worktree that was still loading stays a placeholder after a refresh`() {
        let state = FleetScreenState.loaded(entries: [entry("/a")], hiddenCount: 0)
            .applying(.listed(entries: [entry("/a")], hiddenCount: 0))
        #expect(state.entries[0].state == .loading)
    }

    @Test func `a failed listing is not-a-repository or a git failure`() {
        let notRepo = GitError.notARepository(folder: "/tmp/x").message
        #expect(FleetScreenState.loading.applying(.listFailed(message: notRepo)) == .notARepository)
        #expect(FleetScreenState.loading.applying(.listFailed(message: "boom")) == .gitFailed(message: "boom"))
    }

    @Test func `reloading marks only that worktree as loading`() {
        let state = FleetScreenState.loaded(
            entries: [entry("/a", state: .failed("x")), entry("/b", state: .loaded)],
            hiddenCount: 0,
        ).reloading(path: "/a")
        #expect(state.entries.map(\.state) == [.loading, .loaded])
        #expect(FleetScreenState.loading.reloading(path: "/a") == .loading)
    }

    @Test func `earlier results are kept only for a folder inside one of their worktrees`() {
        let state = FleetScreenState.loaded(entries: [entry("/repo"), entry("/repo-wt")], hiddenCount: 0)
        #expect(state.keptForLoad(of: "/repo/sub", resolve: { $0 }) == state)
        #expect(state.keptForLoad(of: "/other", resolve: { $0 }) == .loading)
        #expect(FleetScreenState.notARepository.keptForLoad(of: "/repo", resolve: { $0 }) == .loading)
    }
}
