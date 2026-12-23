import CafecitoCore
import Testing

@Suite("Find")
struct FindTests {
    @Test func `empty query is nil`() {
        #expect(FindQuery.normalized("") == nil)
    }

    @Test func `whitespace is preserved`() {
        #expect(FindQuery.normalized("  ") == "  ")
    }

    @Test func `query case and punctuation are preserved`() {
        #expect(FindQuery.normalized("AbC.*") == "AbC.*")
    }

    @Test func `empty query has no status`() {
        #expect(FindStatus.text(query: "", index: 3, total: 12) == "")
    }

    @Test func `no matches are reported`() {
        #expect(FindStatus.text(query: "abc", index: 0, total: 0) == "No matches")
    }

    @Test func `match count is shown without a current match`() {
        #expect(FindStatus.text(query: "abc", index: 0, total: 1) == "1 match")
        #expect(FindStatus.text(query: "abc", index: 0, total: 12) == "12 matches")
    }

    @Test func `current match position is shown`() {
        #expect(FindStatus.text(query: "abc", index: 3, total: 12) == "3 of 12")
    }

    @Test func `match limit is shown with a plus sign`() {
        #expect(FindStatus.matchLimit == 1000)
        #expect(FindStatus.text(query: "abc", index: 3, total: 999) == "3 of 999")
        #expect(FindStatus.text(query: "abc", index: 3, total: 1000) == "3 of 1000+")
        #expect(FindStatus.text(query: "abc", index: 0, total: 1000) == "1000+ matches")
        #expect(FindStatus.text(query: "abc", index: 3, total: 1001) == "3 of 1000+")
    }

    @Test func `step opens the bar when no query exists`() {
        #expect(FindShortcutAction.forStep(hasQuery: false) == .showBar)
    }

    @Test func `step searches when a query exists`() {
        #expect(FindShortcutAction.forStep(hasQuery: true) == .step)
    }
}
