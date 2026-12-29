import CafecitoCore
import Testing

struct DiscardOutcomeTests {
    @Test func `nil when nothing failed`() {
        let outcome = DiscardOutcome(discarded: ["a", "b"], notDiscarded: [])
        #expect(outcome.report == nil)
    }

    @Test func `refusal gives prefix`() {
        let outcome = DiscardOutcome(discarded: [], notDiscarded: [], refusal: .stale)
        #expect(outcome.report == "Nothing was discarded. The repository changed, refresh and try again.")
    }

    @Test func `failure lists discarded and not discarded`() {
        let outcome = DiscardOutcome(discarded: ["a", "b"], notDiscarded: ["c"], failure: GitWriteFailure.report("boom"))
        #expect(outcome.report == """
        Discarded: a, b
        Not discarded or not confirmed: c
        boom
        """)
    }

    @Test func `more than five paths shows and N more`() {
        let outcome = DiscardOutcome(discarded: Array(1 ... 7).map(String.init), notDiscarded: [], failure: GitWriteFailure.report("boom"))
        #expect(outcome.report == """
        Discarded: 1, 2, 3, 4, 5 and 2 more
        boom
        """)
    }

    @Test func `empty discarded says nothing confirmed`() {
        let outcome = DiscardOutcome(discarded: [], notDiscarded: ["c"], failure: GitWriteFailure.report("boom"))
        #expect(outcome.report == """
        Nothing was confirmed discarded.
        Not discarded or not confirmed: c
        boom
        """)
    }
}
