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

@Suite("TabSelection move")
struct TabSelectionMoveTests {
    @Test func `moving the selected tab keeps it selected`() {
        var tabs = TabSelection<Int>()
        [1, 2, 3].forEach { tabs.add($0) }
        tabs.move(fromOffsets: [2], toOffset: 0)
        #expect(tabs.selected == 3)
    }

    @Test func `moving another tab keeps the selection`() {
        var tabs = TabSelection<Int>()
        [1, 2, 3].forEach { tabs.add($0) }
        tabs.selected = 2
        tabs.move(fromOffsets: [0], toOffset: 3)
        #expect(tabs.selected == 2)
    }

    @Test func `moving tabs keeps the count and next title`() {
        var tabs = TabSelection<Int>()
        [1, 2, 3].forEach { tabs.add($0) }
        tabs.move(fromOffsets: [0], toOffset: 3)
        #expect(tabs.count == 3)
        #expect(tabs.nextTitle == "tab 4")
    }

    @Test func `removing the selected tab after a move selects its new neighbour`() {
        var tabs = TabSelection<Int>()
        [1, 2, 3].forEach { tabs.add($0) }
        tabs.selected = 2
        tabs.move(fromOffsets: [1], toOffset: 0)
        tabs.remove(2)
        #expect(tabs.selected == 1)
    }
}

@Suite("TabSelection removal")
struct TabSelectionRemovalTests {
    @Test func `removing the selected tab selects the one that takes its place`() {
        var tabs = TabSelection<Int>()
        [1, 2, 3].forEach { tabs.add($0) }
        tabs.selected = 2
        tabs.remove(2)
        #expect(tabs.selected == 3)
        #expect(tabs.count == 2)
    }

    @Test func `removing the last tab selects the previous one`() {
        var tabs = TabSelection<Int>()
        [1, 2].forEach { tabs.add($0) }
        tabs.remove(2)
        #expect(tabs.selected == 1)
    }

    @Test func `removing another tab keeps the selection`() {
        var tabs = TabSelection<Int>()
        [1, 2, 3].forEach { tabs.add($0) }
        tabs.remove(1)
        #expect(tabs.selected == 3)
    }

    @Test func `removing the only tab leaves nothing selected`() {
        var tabs = TabSelection<Int>()
        tabs.add(1)
        tabs.remove(1)
        #expect(tabs.selected == nil)
        #expect(tabs.count == 0)
    }

    @Test func `removing an unknown tab changes nothing`() {
        var tabs = TabSelection<Int>()
        tabs.add(1)
        tabs.remove(9)
        #expect(tabs.selected == 1)
        #expect(tabs.count == 1)
    }
}
