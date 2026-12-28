@testable import CafecitoCore
import Foundation
import Testing

struct FleetScreenModelTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let identity: (String) -> String = { $0 }

    private func entry(
        _ path: String,
        head: Worktree.Head = .branch("main"),
        state: FleetLoadState = .loaded,
        dirty: DirtyCounts? = DirtyCounts(),
        isMain: Bool = false,
        tabs: [FleetTab] = [],
        worktree: Worktree? = nil,
    ) -> FleetEntry {
        FleetEntry(
            worktree: worktree ?? Worktree(path: path, head: head, commit: "abcdef1234567"),
            displayName: URL(filePath: path).lastPathComponent,
            isMain: isMain,
            tabs: tabs,
            state: state,
            dirty: dirty,
        )
    }

    private func model(_ state: FleetScreenState, live: [FleetTab] = [], refreshing: Bool = false) -> FleetScreenModel {
        FleetScreenModel(state: state, liveTabs: live, isRefreshing: refreshing, now: now, resolve: identity)
    }

    private func cards(_ model: FleetScreenModel) -> [FleetCard] {
        if case let .cards(cards) = model.content { cards } else { [] }
    }

    @Test func `non-loaded states show friendly messages`() {
        guard case let .message(_, _, retry) = model(.noFolder).content else {
            Issue.record("no message")
            return
        }
        #expect(!retry)
        guard case let .message(title, _, notRepoRetry) = model(.notARepository).content else {
            Issue.record("no message")
            return
        }
        #expect(title == "Not a Git repository")
        #expect(!notRepoRetry)
        guard case let .message(_, detail, failedRetry) = model(.gitFailed(message: "boom")).content else {
            Issue.record("no message")
            return
        }
        #expect(detail == "boom")
        #expect(failedRetry)
        #expect(model(.loading).content == .loading)
    }

    @Test func `header counts worktrees and those with changes`() {
        let entries = [
            entry("/r", isMain: true), entry("/r-a", dirty: DirtyCounts(staged: 1, changed: 1)),
            entry("/r-b", dirty: DirtyCounts(untracked: 2, changed: 2)), entry("/r-c"),
        ]
        let result = model(.loaded(entries: entries, hiddenCount: 0))
        #expect(result.repositoryName == "r")
        #expect(result.summary == "4 worktrees, 2 with changes")
        #expect(result.headerVoiceOver == "r, 4 worktrees, 2 with changes")
    }

    @Test func `header is singular and counts worktrees still loading`() {
        #expect(FleetScreenModel.summary([entry("/a")]) == "1 worktree")
        let loading = FleetScreenModel.summary([entry("/a"), entry("/b", state: .loading, dirty: nil)])
        #expect(loading == "2 worktrees, 1 loading")
    }

    @Test func `hidden worktrees add a note`() {
        let result = model(.loaded(entries: [entry("/a"), entry("/b")], hiddenCount: 7))
        #expect(result.hiddenNote == "7 more not shown")
        #expect(result.headerVoiceOver.hasSuffix("7 more not shown"))
        #expect(model(.loaded(entries: [entry("/a"), entry("/b")], hiddenCount: 0)).hiddenNote == nil)
    }

    @Test func `empty and single worktree lists explain themselves`() {
        #expect(model(.loaded(entries: [], hiddenCount: 0)).emptyNote == "No worktrees found.")
        #expect(model(.loaded(entries: [entry("/a")], hiddenCount: 0)).emptyNote == "This repository has only one worktree.")
        #expect(model(.loaded(entries: [entry("/a"), entry("/b")], hiddenCount: 0)).emptyNote == nil)
    }

    @Test func `branch text names the branch or the detached commit`() {
        #expect(FleetScreenModel.branchText(entry("/a")) == "main")
        #expect(FleetScreenModel.branchText(entry("/a", head: .detached)) == "Detached at abcdef1")
        #expect(FleetScreenModel.branchText(entry("/a", head: .bare)) == "Bare repository")
        let unknown = entry("/a", worktree: Worktree(path: "/a", head: .detached))
        #expect(FleetScreenModel.branchText(unknown) == "Detached at unknown commit")
    }

    @Test func `dirty badges list only non-zero counts with text and symbols`() {
        let badges = FleetScreenModel.dirtyBadges(DirtyCounts(staged: 2, unstaged: 0, untracked: 1, conflicted: 3, changed: 6))
        #expect(badges.map(\.text) == ["2 staged", "1 untracked", "3 conflicted"])
        #expect(badges.allSatisfy { !$0.symbol.isEmpty })
        #expect(FleetScreenModel.dirtyBadges(nil).isEmpty)
        #expect(FleetScreenModel.dirtyBadges(DirtyCounts()).isEmpty)
    }

    @Test func `clean is shown only for a loaded clean worktree`() {
        let result = cards(model(.loaded(entries: [
            entry("/a"), entry("/b", dirty: DirtyCounts(unstaged: 1, changed: 1)), entry("/c", state: .loading, dirty: nil),
        ], hiddenCount: 0)))
        #expect(result.map(\.showsClean) == [true, false, false])
    }

    @Test func `flags carry their reasons`() {
        let locked = Worktree(path: "/a", head: .branch("x"), isLocked: true, lockReason: "on a usb stick")
        let prunable = Worktree(path: "/b", head: .branch("y"), isPrunable: true, pruneReason: "gitdir file points to non-existent location")
        #expect(FleetScreenModel.flags(entry("/a", worktree: locked)).map(\.text) == ["Locked: on a usb stick"])
        #expect(FleetScreenModel.flags(entry("/b", worktree: prunable)).map(\.text) == ["Prunable: gitdir file points to non-existent location"])
        #expect(FleetScreenModel.flags(entry("/c", head: .bare)).map(\.text) == ["Bare"])
        #expect(FleetScreenModel.flags(entry("/d", state: .missing, dirty: nil)).map(\.text) == ["Folder missing"])
        #expect(FleetScreenModel.flags(entry("/e")).isEmpty)
    }

    @Test func `opening a terminal is refused for bare and missing worktrees with a reason`() {
        let prunable = Worktree(path: "/p", head: .branch("y"), isPrunable: true)
        #expect(FleetScreenModel.openTerminalDisabledReason(entry("/a")) == nil)
        #expect(FleetScreenModel.openTerminalDisabledReason(entry("/b", head: .bare)) == "Bare repository, no working folder")
        #expect(FleetScreenModel.openTerminalDisabledReason(entry("/c", state: .missing, dirty: nil)) == "The folder is missing")
        #expect(FleetScreenModel.openTerminalDisabledReason(entry("/p", worktree: prunable)) == "The folder is missing")
        let locked = Worktree(path: "/l", head: .branch("z"), isLocked: true)
        #expect(FleetScreenModel.openTerminalDisabledReason(entry("/l", worktree: locked)) == nil)
    }

    @Test func `tracking and last commit appear on the card`() {
        var withDetails = entry("/a")
        withDetails.tracking = Tracking(ahead: 1, behind: 0)
        withDetails.lastCommit = LastCommit(shortHash: "abc", subject: "Fix it", date: now.addingTimeInterval(-7200))
        let card = FleetScreenModel.card(withDetails, now: now)
        #expect(card.trackingText == "1 ahead")
        #expect(card.commitText == "Fix it, 2 hours ago")
        #expect(FleetScreenModel.card(entry("/b"), now: now).commitText == nil)
    }

    // MARK: Live tabs

    private func tab(_ id: UUID = UUID(), _ title: String = "t", _ directory: String, agent: AgentCard.State? = nil) -> FleetTab {
        FleetTab(id: id, title: title, directory: directory, agent: agent)
    }

    @Test func `fresh tab titles and agent states replace the load-time snapshot by id`() {
        let id = UUID()
        let entries = [entry("/a", tabs: [tab(id, "old", "/a", agent: .idle)])]
        let live = [tab(id, "new", "/a", agent: .waiting)]
        let result = cards(model(.loaded(entries: entries, hiddenCount: 0), live: live))
        #expect(result[0].entry.tabs == live)
    }

    @Test func `closed tabs disappear`() {
        let entries = [entry("/a", tabs: [tab(UUID(), "gone", "/a")])]
        #expect(cards(model(.loaded(entries: entries, hiddenCount: 0)))[0].entry.tabs.isEmpty)
    }

    @Test func `tabs opened after the load are attributed to the deepest containing worktree`() {
        let entries = [entry("/r", isMain: true), entry("/r/nested")]
        let opened = tab(UUID(), "new", "/r/nested/src")
        let result = cards(model(.loaded(entries: entries, hiddenCount: 0), live: [opened]))
        #expect(result[0].entry.tabs.isEmpty)
        #expect(result[1].entry.tabs == [opened])
    }

    @Test func `a tab that changed folder moves to its new worktree`() {
        let id = UUID()
        let entries = [entry("/a", tabs: [tab(id, "t", "/a")]), entry("/b")]
        let moved = tab(id, "t", "/b/deep")
        let result = cards(model(.loaded(entries: entries, hiddenCount: 0), live: [moved]))
        #expect(result[0].entry.tabs.isEmpty)
        #expect(result[1].entry.tabs == [moved])
    }

    @Test func `a tab outside every worktree is not shown and a duplicate id counts once`() {
        let id = UUID()
        let entries = [entry("/a", tabs: [tab(id, "t", "/a")]), entry("/b", tabs: [tab(id, "t", "/b")])]
        let outside = tab(UUID(), "x", "/elsewhere")
        let result = cards(model(.loaded(entries: entries, hiddenCount: 0), live: [tab(id, "t", "/a"), outside]))
        #expect(result.flatMap(\.entry.tabs).count == 1)
    }

    @Test func `the first tab is the one a card opens`() {
        let first = tab(UUID(), "one", "/a")
        let entries = [entry("/a", tabs: [first, tab(UUID(), "two", "/a")])]
        let result = cards(model(.loaded(entries: entries, hiddenCount: 0), live: entries[0].tabs))
        #expect(result[0].firstTab == first)
    }

    @Test func `refreshing is passed through for every state`() {
        #expect(model(.loading, refreshing: true).isRefreshing)
        #expect(model(.gitFailed(message: "x"), refreshing: true).isRefreshing)
        #expect(!model(.noFolder).isRefreshing)
    }

    @Test func `loading and missing cards offer no tab or terminal actions`() {
        let chip = tab(UUID(), "t", "/a")
        let loading = FleetScreenModel.card(entry("/a", state: .loading, dirty: nil, tabs: [chip]), now: now)
        #expect(loading.firstTab == nil)
        #expect(!loading.canOpenTerminal)
        let missing = FleetScreenModel.card(entry("/b", state: .missing, dirty: nil, tabs: [chip]), now: now)
        #expect(missing.firstTab == nil)
        #expect(!missing.canOpenTerminal)
        let loaded = FleetScreenModel.card(entry("/c", tabs: [chip]), now: now)
        #expect(loaded.firstTab == chip)
        #expect(loaded.canOpenTerminal)
    }
}
