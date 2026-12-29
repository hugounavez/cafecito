@testable import CafecitoCore
import Foundation
import Testing

struct FleetStatusTests {
    private func parse(_ records: [String]) -> FleetStatus {
        FleetStatus.parse(Data((records.joined(separator: "\0") + "\0").utf8))
    }

    @Test func `counts staged unstaged untracked and conflicted`() {
        let status = parse(["## main...origin/main [ahead 2, behind 1]", "A  a", " M b", "MM c", "?? d", "UU e", "!! f"])
        #expect(status.dirty == DirtyCounts(staged: 2, unstaged: 2, untracked: 1, conflicted: 1, changed: 5))
        #expect(status.tracking == Tracking(ahead: 2, behind: 1))
    }

    @Test func `a clean worktree has no changes`() {
        let status = parse(["## main...origin/main"])
        #expect(status.dirty.isClean)
        #expect(status.tracking == Tracking(ahead: 0, behind: 0))
    }

    @Test func `no upstream gives no tracking`() {
        #expect(parse(["## main"]).tracking == nil)
        #expect(parse(["## No commits yet on main"]).tracking == nil)
        #expect(parse(["## HEAD (no branch)"]).tracking == nil)
    }

    @Test func `a gone upstream gives no tracking`() {
        #expect(parse(["## main...origin/main [gone]"]).tracking == nil)
    }

    @Test func `only ahead or only behind`() {
        #expect(parse(["## m...o/m [ahead 3]"]).tracking == Tracking(ahead: 3, behind: 0))
        #expect(parse(["## m...o/m [behind 4]"]).tracking == Tracking(ahead: 0, behind: 4))
    }

    @Test func `a renamed file with its original path counts once`() {
        let status = parse(["## main", "R  new", "old", " M other"])
        #expect(status.dirty.changed == 2)
        #expect(status.dirty.staged == 1)
    }

    @Test func `output without a header still counts files`() {
        let status = parse(["?? a"])
        #expect(status.dirty.untracked == 1)
        #expect(status.tracking == nil)
    }

    @Test func `empty output is clean`() {
        #expect(FleetStatus.parse(Data()).dirty.isClean)
    }
}
