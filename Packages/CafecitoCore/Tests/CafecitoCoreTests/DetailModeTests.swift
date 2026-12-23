import CafecitoCore
import Testing

@Suite("DetailMode")
struct DetailModeTests {
    private func overview() -> DetailModeState {
        var state = DetailModeState()
        state.show(.overview)
        return state
    }

    @Test func `starts in the terminal`() {
        #expect(DetailModeState().mode == .terminal)
    }

    @Test func `showing the overview and the terminal switches the mode`() {
        var state = overview()
        #expect(state.mode == .overview)
        state.show(.terminal)
        #expect(state.mode == .terminal)
    }

    @Test func `opening a card returns to the terminal`() {
        var state = overview()
        state.cardOpened()
        #expect(state.mode == .terminal)
    }

    @Test func `clicking a sidebar tab returns to the terminal`() {
        var state = overview()
        state.sidebarClicked()
        #expect(state.mode == .terminal)
    }

    @Test func `a selection change to another tab returns to the terminal`() {
        var state = overview()
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
    }

    @Test func `closing the selected tab keeps the overview open`() {
        var state = overview()
        state.selectionChanged(previousTabClosed: true)
        #expect(state.mode == .overview)
    }

    @Test func `selection changes in the terminal stay in the terminal`() {
        var state = DetailModeState()
        state.selectionChanged(previousTabClosed: true)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
    }
}

extension DetailModeTests {
    @Test func `timeline switches modes and terminal navigation returns to terminal`() {
        var state = DetailModeState()
        state.show(.timeline)
        #expect(state.mode == .timeline)
        state.cardOpened()
        #expect(state.mode == .terminal)
        state.show(.timeline)
        state.sidebarClicked()
        #expect(state.mode == .terminal)
        state.show(.timeline)
        state.selectionChanged(previousTabClosed: true)
        #expect(state.mode == .timeline)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
    }

    @Test func `changes switches modes and terminal navigation returns to terminal`() {
        var state = DetailModeState()
        state.show(.changes)
        #expect(state.mode == .changes)
        state.cardOpened()
        #expect(state.mode == .terminal)
        state.show(.changes)
        state.sidebarClicked()
        #expect(state.mode == .terminal)
        state.show(.changes)
        state.selectionChanged(previousTabClosed: true)
        #expect(state.mode == .changes)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
    }
}

extension DetailModeTests {
    @Test func `fleet switches modes and terminal navigation returns to terminal`() {
        var state = DetailModeState()
        state.show(.fleet)
        #expect(state.mode == .fleet)
        state.cardOpened()
        #expect(state.mode == .terminal)
        state.show(.fleet)
        state.sidebarClicked()
        #expect(state.mode == .terminal)
        state.show(.fleet)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
        state.show(.fleet)
        state.selectionChanged(previousTabClosed: true)
        #expect(state.mode == .fleet)
    }
}

extension DetailModeTests {
    @Test func `opening a diff from the inspector shows the changes`() {
        var state = DetailModeState()
        state.openChangesFromInspector(switchingTab: false)
        #expect(state.mode == .changes)
    }

    @Test func `opening a diff again while in changes stays in changes`() {
        var state = DetailModeState()
        state.show(.changes)
        state.openChangesFromInspector(switchingTab: false)
        #expect(state.mode == .changes)
    }

    @Test func `opening a diff from other modes returns to changes`() {
        for mode in [DetailMode.fleet, .timeline, .overview] {
            var state = DetailModeState()
            state.show(mode)
            state.openChangesFromInspector(switchingTab: false)
            #expect(state.mode == .changes)
        }
    }

    @Test func `switching tabs for the diff keeps the changes once`() {
        var state = DetailModeState()
        state.openChangesFromInspector(switchingTab: true)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .changes)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
    }

    @Test func `a plain open does not swallow a later tab switch`() {
        var state = DetailModeState()
        state.openChangesFromInspector(switchingTab: false)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
    }

    @Test func `showing another mode drops the pending tab switch`() {
        var state = DetailModeState()
        state.openChangesFromInspector(switchingTab: true)
        state.show(.fleet)
        state.show(.changes)
        state.selectionChanged(previousTabClosed: false)
        #expect(state.mode == .terminal)
    }
}
