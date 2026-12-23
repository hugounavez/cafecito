@testable import CafecitoCore
import Foundation
import Testing

struct FleetPlacementTests {
    private func entry(_ path: String, name: String? = nil, main: Bool = false, current: Bool = false) -> FleetEntry {
        FleetEntry(
            worktree: Worktree(path: path, head: .branch("x")),
            displayName: name ?? URL(filePath: path).lastPathComponent,
            isMain: main,
            isCurrent: current,
        )
    }

    private func tab(_ directory: String, _ title: String = "t") -> FleetTab {
        FleetTab(id: UUID(), title: title, directory: directory)
    }

    @Test func `names use the last component`() {
        #expect(FleetPlacement.displayNames(for: ["/a/app", "/a/app-fix"]) == ["/a/app": "app", "/a/app-fix": "app-fix"])
    }

    @Test func `duplicate names grow a parent prefix until unique`() {
        let names = FleetPlacement.displayNames(for: ["/work/one/app", "/work/two/app", "/work/other"])
        #expect(names["/work/one/app"] == "one/app")
        #expect(names["/work/two/app"] == "two/app")
        #expect(names["/work/other"] == "other")
    }

    @Test func `names that clash two levels up need two prefixes`() {
        let names = FleetPlacement.displayNames(for: ["/a/x/app", "/b/x/app"])
        #expect(names["/a/x/app"] == "a/x/app")
        #expect(names["/b/x/app"] == "b/x/app")
    }

    @Test func `a trailing slash does not change the name`() {
        #expect(FleetPlacement.displayNames(for: ["/a/app/"])["/a/app/"] == "app")
    }

    @Test func `the root path keeps its own name`() {
        #expect(FleetPlacement.displayNames(for: ["/"])["/"] == "/")
    }

    @Test func `a tab goes to the deepest worktree containing it`() {
        let parent = tab("/a/repo/src")
        let nested = tab("/a/repo/.worktrees/fix/src")
        let result = FleetPlacement.attribute(
            tabs: [parent, nested],
            to: ["/a/repo", "/a/repo/.worktrees/fix"],
            resolve: { $0 },
        )
        #expect(result["/a/repo"] == [parent])
        #expect(result["/a/repo/.worktrees/fix"] == [nested])
    }

    @Test func `a prefix lookalike is not inside the worktree`() {
        let result = FleetPlacement.attribute(tabs: [tab("/a/repo-2/src")], to: ["/a/repo"], resolve: { $0 })
        #expect(result.isEmpty)
    }

    @Test func `trailing slashes do not break containment`() {
        let inside = tab("/a/repo/")
        let result = FleetPlacement.attribute(tabs: [inside], to: ["/a/repo/"], resolve: { $0 })
        #expect(result["/a/repo/"] == [inside])
    }

    @Test func `matching is case sensitive`() {
        let result = FleetPlacement.attribute(tabs: [tab("/A/Repo")], to: ["/a/repo"], resolve: { $0 })
        #expect(result.isEmpty)
    }

    @Test func `symlinked folders resolve to the worktree`() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "cafecito-fleet-\(UUID().uuidString)")
        let real = root.appending(path: "real")
        try FileManager.default.createDirectory(at: real.appending(path: "src"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appending(path: "link"), withDestinationURL: real)
        defer { try? FileManager.default.removeItem(at: root) }
        let inside = tab(root.appending(path: "link/src").path)
        #expect(FleetPlacement.attribute(tabs: [inside], to: [real.path])[real.path] == [inside])
    }

    @Test func `main sorts first then current then name`() {
        let sorted = FleetPlacement.sorted([
            entry("/a/zeta"),
            entry("/a/alpha"),
            entry("/a/beta", current: true),
            entry("/a/main", main: true),
        ])
        #expect(sorted.map(\.displayName) == ["main", "beta", "alpha", "zeta"])
    }

    @Test func `a current main worktree stays first`() {
        let sorted = FleetPlacement.sorted([entry("/a/b", current: true), entry("/a/m", main: true, current: true)])
        #expect(sorted.map(\.displayName) == ["m", "b"])
    }

    @Test func `sorting is stable for equal names and numeric aware`() {
        let first = entry("/x/app", name: "App")
        let second = entry("/y/app", name: "app")
        let sorted = FleetPlacement.sorted([entry("/a/w10"), entry("/a/w2"), second, first])
        #expect(sorted.map(\.path) == ["/y/app", "/x/app", "/a/w2", "/a/w10"])
    }
}
