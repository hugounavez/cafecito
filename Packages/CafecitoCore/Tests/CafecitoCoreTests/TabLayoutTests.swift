import CafecitoCore
import Foundation
import Testing

@Suite("TabLayout")
struct TabLayoutTests {
    @Test func `JSON round trip preserves the layout and tab order`() throws {
        let first = TabLayout.Tab(id: UUID(), name: "tab 2", directory: "/tmp")
        let second = TabLayout.Tab(id: UUID(), name: "tab 1", directory: "/Users")
        let layout = TabLayout(tabs: [first, second], selected: second.id)

        let data = try JSONEncoder().encode(layout)
        let decoded = try JSONDecoder().decode(TabLayout.self, from: data)

        #expect(decoded == layout)
        #expect(decoded.tabs.map(\.id) == [first.id, second.id])
    }

    @Test func `encoded JSON includes the current version`() throws {
        let layout = TabLayout(tabs: [], selected: nil)
        let data = try JSONEncoder().encode(layout)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(json["version"] as? Int == 1)
        #expect(layout.version == TabLayout.currentVersion)
    }

    @Test func `unknown directory and selection survive a round trip`() throws {
        let layout = TabLayout(
            tabs: [.init(id: UUID(), name: "tab 1", directory: nil)],
            selected: nil,
        )

        let data = try JSONEncoder().encode(layout)
        let decoded = try JSONDecoder().decode(TabLayout.self, from: data)

        #expect(decoded == layout)
        #expect(decoded.tabs.first?.directory == nil)
        #expect(decoded.selected == nil)
    }
}
