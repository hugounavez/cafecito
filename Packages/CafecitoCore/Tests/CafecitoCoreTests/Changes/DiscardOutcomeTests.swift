import CafecitoCore
import Testing

struct DiscardOutcomeTests {
    @Test func nilWhenNothingFailed() {
        let outcome = DiscardOutcome(discarded: ["a", "b"], notDiscarded: [])
        #expect(outcome.report == nil)
    }

    @Test func refusalGivesPrefix() {
        let outcome = DiscardOutcome(discarded: [], notDiscarded: [], refusal: .stale)
        #expect(outcome.report == "Nothing was discarded. The repository changed, refresh and try again.")
    }

    @Test func failureListsDiscardedAndNotDiscarded() {
        let outcome = DiscardOutcome(discarded: ["a", "b"], notDiscarded: ["c"], failure: GitWriteFailure.report("boom"))
        #expect(outcome.report == """
        Discarded: a, b
        Not discarded or not confirmed: c
        boom
        """)
    }

    @Test func moreThanFivePathsShowsAndNMore() {
        let outcome = DiscardOutcome(discarded: Array(1...7).map(String.init), notDiscarded: [], failure: GitWriteFailure.report("boom"))
        #expect(outcome.report == """
        Discarded: 1, 2, 3, 4, 5 and 2 more
        boom
        """)
    }

    @Test func emptyDiscardedSaysNothingConfirmed() {
        let outcome = DiscardOutcome(discarded: [], notDiscarded: ["c"], failure: GitWriteFailure.report("boom"))
        #expect(outcome.report == """
        Nothing was confirmed discarded.
        Not discarded or not confirmed: c
        boom
        """)
    }
}
