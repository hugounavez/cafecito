@testable import CafecitoCore
import Foundation
import Testing

struct FleetSummaryTests {

    @Test func `clean when nothing changed`() {
        let counts = DirtyCounts(changed: 0)
        #expect(FleetSummary.changes(counts) == "clean")
    }

    @Test func `one change is singular`() {
        let counts = DirtyCounts(changed: 1)
        #expect(FleetSummary.changes(counts) == "1 change")
    }

    @Test func `several changes are plural`() {
        let counts = DirtyCounts(changed: 3)
        #expect(FleetSummary.changes(counts) == "3 changes")
    }


    @Test func `tracking combines ahead and behind`() {
        let tracking = Tracking(ahead: 2, behind: 1)
        #expect(FleetSummary.tracking(tracking) == "2 ahead, 1 behind")
    }

    @Test func `tracking with only ahead`() {
        let tracking = Tracking(ahead: 3, behind: 0)
        #expect(FleetSummary.tracking(tracking) == "3 ahead")
    }

    @Test func `tracking with only behind`() {
        let tracking = Tracking(ahead: 0, behind: 4)
        #expect(FleetSummary.tracking(tracking) == "4 behind")
    }

    @Test func `tracking with nothing to push or pull is up to date`() {
        let tracking = Tracking(ahead: 0, behind: 0)
        #expect(FleetSummary.tracking(tracking) == "up to date")
    }


    @Test func `age under a minute is just now`() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(FleetSummary.age(of: now.addingTimeInterval(-30), now: now) == "just now")
    }

    @Test func `age of one minute`() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(FleetSummary.age(of: now.addingTimeInterval(-60), now: now) == "1 minute ago")
    }

    @Test func `age in hours`() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(FleetSummary.age(of: now.addingTimeInterval(-2 * 3600), now: now) == "2 hours ago")
    }

    @Test func `age in days`() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(FleetSummary.age(of: now.addingTimeInterval(-3 * 86_400), now: now) == "3 days ago")
    }

    @Test func `age of a week`() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(FleetSummary.age(of: now.addingTimeInterval(-604_800), now: now) == "1 week ago")
    }

    @Test func `age of 400 days is one year`() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(FleetSummary.age(of: now.addingTimeInterval(-400 * 86_400), now: now) == "1 year ago")
    }

    @Test func `a commit dated in the future reads as just now`() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(FleetSummary.age(of: now.addingTimeInterval(500), now: now) == "just now")
    }

    private func entry(
        _ head: Worktree.Head = .branch("feature/x"),
        isLocked: Bool = false,
        state: FleetLoadState = .loaded,
        tabs: [FleetTab] = [],
    ) -> FleetEntry {
        FleetEntry(
            worktree: Worktree(path: "/r/app", head: head, commit: "0123456789abcdef", isLocked: isLocked, lockReason: isLocked ? "usb" : nil),
            displayName: "app",
            isMain: true,
            state: state,
            dirty: DirtyCounts(conflicted: 1, changed: 3),
            tracking: Tracking(ahead: 2, behind: 1),
            lastCommit: LastCommit(shortHash: "abc", subject: "Fix it", date: Date(timeIntervalSince1970: 0)),
        )
        .with(tabs: tabs)
    }

    @Test func `voice over reads the whole worktree`() {
        let tabs = [
            FleetTab(id: UUID(), title: "a", directory: "/r/app", agent: .waiting),
            FleetTab(id: UUID(), title: "b", directory: "/r/app", agent: .working),
        ]
        let text = FleetSummary.voiceOver(entry(isLocked: true, tabs: tabs), now: Date(timeIntervalSince1970: 86_400))
        #expect(text == "app, main worktree, on feature/x, locked, usb, 3 changes, 1 conflicted, 2 ahead, 1 behind, last commit Fix it, 1 day ago, 2 tabs open, 1 agent working, 1 agent needs attention")
    }

    @Test func `a branch named bare is not announced as a bare repository`() {
        let text = FleetSummary.voiceOver(entry(.branch("bare")), now: .now)
        #expect(text.contains("on bare"))
        #expect(!text.contains("bare repository"))
    }

    @Test func `voice over for a detached head names the commit`() {
        #expect(FleetSummary.voiceOver(entry(.detached), now: .now).contains("on detached at 0123456"))
    }

    @Test func `voice over skips git details for a missing folder`() {
        let text = FleetSummary.voiceOver(entry(state: .missing), now: .now)
        #expect(text.contains("folder is missing"))
        #expect(!text.contains("changes"))
    }

    @Test func `voice over includes a failure message`() {
        #expect(FleetSummary.voiceOver(entry(state: .failed("boom")), now: .now).contains("could not be read, boom"))
    }
}

private extension FleetEntry {
    func with(tabs: [FleetTab]) -> FleetEntry {
        var copy = self
        copy.tabs = tabs
        return copy
    }
}
