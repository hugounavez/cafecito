import CafecitoCore
import Testing

@Suite("Find edge cases")
struct FindEdgeCaseTests {
    @Test func `single space is preserved`() {
        #expect(FindQuery.normalized(" ") == " ")
    }

    @Test func `tab is preserved`() {
        #expect(FindQuery.normalized("\t") == "\t")
    }

    @Test func `newline is preserved`() {
        #expect(FindQuery.normalized("\n") == "\n")
    }

    @Test func `unicode is preserved`() {
        #expect(FindQuery.normalized("ÉCOLE") == "ÉCOLE")
    }

    @Test func `emoji is preserved`() {
        #expect(FindQuery.normalized("🔍") == "🔍")
    }

    @Test func `single match position is shown`() {
        #expect(FindStatus.text(query: "abc", index: 1, total: 1) == "1 of 1")
    }

    @Test func `last match position is shown`() {
        #expect(FindStatus.text(query: "abc", index: 12, total: 12) == "12 of 12")
    }

    @Test func `two matches are shown`() {
        #expect(FindStatus.text(query: "abc", index: 0, total: 2) == "2 matches")
    }

    @Test func `space query with no matches is reported`() {
        #expect(FindStatus.text(query: " ", index: 0, total: 0) == "No matches")
    }

    @Test func `query with no matches is reported`() {
        #expect(FindStatus.text(query: "x", index: 0, total: 0) == "No matches")
    }

    @Test func `negative total is reported as no matches`() {
        #expect(FindStatus.text(query: "x", index: 0, total: -1) == "No matches")
    }
}
