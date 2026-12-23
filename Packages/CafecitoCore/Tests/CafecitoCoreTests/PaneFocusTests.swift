import CafecitoCore
import Testing

@Suite("PaneFocus")
struct PaneFocusTests {
    @Test func `focus moves from the terminal to the feed`() {
        #expect(PaneFocus.next(terminalIsFocused: true) == .feed)
    }

    @Test func `focus returns to the terminal from anywhere else`() {
        #expect(PaneFocus.next(terminalIsFocused: false) == .terminal)
    }
}
