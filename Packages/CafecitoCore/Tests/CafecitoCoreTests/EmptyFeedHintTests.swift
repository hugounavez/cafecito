import CafecitoCore
import Testing

@Suite("EmptyFeedHint")
struct EmptyFeedHintTests {
    @Test func `explains automatic recording in a wrapped tab`() {
        #expect(EmptyFeedHint.detail(isWrapped: true) == "Run claude in the terminal and activity is recorded automatically, or press Cmd+E to run it for you.")
    }

    @Test func `points to Cmd+E in an unwrapped tab`() {
        #expect(EmptyFeedHint.detail(isWrapped: false) == "Run claude with Cmd+E to record its activity. Typing claude in this tab is not recorded, because the wrapper is off or unavailable.")
    }
}
