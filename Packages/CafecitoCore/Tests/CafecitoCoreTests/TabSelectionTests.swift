import CafecitoCore
import Foundation
import Testing

@Suite("TabSelection")
struct TabSelectionTests {
    @Test func `starts empty with nothing selected`() {
        let tabs = TabSelection<UUID>()
        #expect(tabs.count == 0)
        #expect(tabs.selected == nil)
        #expect(tabs.nextTitle == "tab 1")
    }

    @Test func `adding a tab selects it`() {
        var tabs = TabSelection<Int>()
        tabs.add(1)
        tabs.add(2)
        #expect(tabs.count == 2)
        #expect(tabs.selected == 2)
    }

    @Test func `titles count the tabs already open`() {
        var tabs = TabSelection<Int>()
        tabs.add(1)
        tabs.add(2)
        #expect(tabs.nextTitle == "tab 3")
    }

    @Test func `only the selected tab is visible`() {
        var tabs = TabSelection<Int>()
        tabs.add(1)
        tabs.add(2)
        #expect(!tabs.isSelected(1))
        #expect(tabs.isSelected(2))
        tabs.selected = 1
        #expect(tabs.isSelected(1))
        #expect(!tabs.isSelected(2))
    }

    @Test func `clearing the selection hides every tab`() {
        var tabs = TabSelection<Int>()
        tabs.add(1)
        tabs.selected = nil
        #expect(!tabs.isSelected(1))
    }
}
