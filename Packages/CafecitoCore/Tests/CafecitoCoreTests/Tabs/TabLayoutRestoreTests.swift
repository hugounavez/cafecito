import CafecitoCore
import Foundation
import Testing

@Suite("TabLayoutRestore")
struct TabLayoutRestoreTests {
    @Test func `valid layout preserves order and selection`() throws {
        let tabs = [tab(), tab(directory: "/Users")]
        let layout = TabLayout(tabs: tabs, selected: tabs.last?.id)
        let restored = try restore(layout)
        #expect(restored.layout == layout)
        #expect(restored.notices.isEmpty)
    }

    @Test func `version one migrates default and custom names`() throws {
        let tabs = [tab(name: "tab 3"), tab(name: "api")]
        let restored = try restore(TabLayout(version: 1, tabs: tabs, selected: tabs.last?.id))

        #expect(restored.layout.version == 2)
        #expect(restored.layout.tabs.map(\.customName) == [nil, "api"])
        #expect(restored.layout.tabs.map(\.name) == ["tab 3", "api"])
        #expect(restored.layout.selected == tabs.last?.id)
        #expect(restored.notices.isEmpty)
    }

    @Test func `version two normalizes custom names`() throws {
        let tabs = [
            TabLayout.Tab(id: UUID(), name: "tab 3", directory: "/tmp", customName: " tab 3 "),
            TabLayout.Tab(id: UUID(), name: "api", directory: "/tmp", customName: " \n"),
            tab(name: "api"),
        ]
        let restored = try restore(TabLayout(tabs: tabs, selected: nil))

        #expect(restored.layout.tabs.map(\.customName) == ["tab 3", nil, nil])
        #expect(restored.notices.isEmpty)
    }

    @Test(arguments: [Data("not JSON".utf8), Data()])
    func `unreadable data reports the decoder reason`(data: Data) {
        guard case let .failure(.unreadable(reason)) = TabLayoutRestore.restore(from: data) else {
            Issue.record("Expected unreadable data")
            return
        }
        #expect(!reason.isEmpty)
    }

    @Test(arguments: [0, 3, 99])
    func `unsupported versions are checked before the rest of the layout`(version: Int) {
        let data = Data("{\"version\":\(version)}".utf8)
        #expect(TabLayoutRestore.restore(from: data) == .failure(.unsupportedVersion(version)))
    }

    @Test func `duplicate IDs keep the first tab`() throws {
        let first = tab()
        let duplicate = TabLayout.Tab(id: first.id, name: "duplicate", directory: "/Users")
        let restored = try restore(TabLayout(tabs: [first, duplicate], selected: first.id))
        #expect(restored.layout.tabs == [first])
        #expect(restored.layout.selected == first.id)
        #expect(restored.notices.count == 1)
        #expect(restored.notices.first?.contains("duplicate") == true)
    }

    @Test func `blank names are dropped from version one files`() throws {
        let blank = tab(name: " \n\t")
        let valid = tab()
        let restored = try restore(TabLayout(version: 1, tabs: [blank, valid], selected: blank.id))
        #expect(restored.layout.tabs.map(\.id) == [valid.id])
        #expect(restored.layout.selected == nil)
        #expect(restored.notices.count == 1)
    }

    @Test func `version two keeps a tab whose saved title is blank`() throws {
        let blank = tab(name: " ")
        let restored = try restore(TabLayout(tabs: [blank], selected: blank.id))
        #expect(restored.layout.tabs == [blank])
        #expect(restored.notices.isEmpty)
    }

    @Test(arguments: ["relative", ""])
    func `invalid directories are dropped`(directory: String) throws {
        let invalid = tab(directory: directory)
        let valid = tab()
        let restored = try restore(TabLayout(tabs: [invalid, valid], selected: nil))
        #expect(restored.layout.tabs == [valid])
        #expect(restored.notices.count == 1)
    }

    @Test func `nil directory is kept`() throws {
        let unknown = tab(directory: nil)
        let restored = try restore(TabLayout(tabs: [unknown], selected: nil))
        #expect(restored.layout.tabs == [unknown])
        #expect(restored.notices.isEmpty)
    }

    @Test func `tab count is capped and reports omitted tabs`() throws {
        let tabs = (0 ..< 53).map { _ in tab() }
        let restored = try restore(TabLayout(tabs: tabs, selected: tabs.last?.id))
        #expect(restored.layout.tabs == Array(tabs.prefix(50)))
        #expect(restored.layout.selected == nil)
        #expect(restored.notices.count == 1)
        #expect(restored.notices.first?.contains("3 tabs") == true)
    }

    @Test func `missing selection becomes nil`() throws {
        let restored = try restore(TabLayout(tabs: [tab()], selected: UUID()))
        #expect(restored.layout.selected == nil)
    }

    @Test func `zero tabs is a valid layout`() throws {
        let layout = TabLayout(tabs: [], selected: nil)
        let restored = try restore(layout)
        #expect(restored.layout == layout)
        #expect(restored.notices.isEmpty)
    }

    private func tab(name: String = "tab 1", directory: String? = "/tmp") -> TabLayout.Tab {
        TabLayout.Tab(id: UUID(), name: name, directory: directory)
    }

    private func restore(_ layout: TabLayout) throws -> TabLayoutRestore.Restored {
        try TabLayoutRestore.restore(from: JSONEncoder().encode(layout)).get()
    }
}
