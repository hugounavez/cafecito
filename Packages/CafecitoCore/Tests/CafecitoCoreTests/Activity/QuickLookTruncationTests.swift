import CafecitoCore
import Foundation
import Testing

@Suite("QuickLookSummary truncation")
struct QuickLookTruncationTests {
    @Test(
        "truncates to the limit, keeps the first line, and returns empty for non-positive limits",
        arguments: [
            ("hello", 10, "hello"),
            ("", 5, ""),
            ("  padded  ", 20, "padded"),
            ("line one\nline two", 20, "line one"),
            ("abcdefghij", 5, "abcd…"),
            ("abcde", 5, "abcde"),
            ("abcdef", 5, "abcd…"),
            ("héllo wörld", 6, "héllo…"),
            ("emoji 😀😀😀", 8, "emoji 😀…"),
            ("anything", 0, ""),
        ],
    )
    func `truncates`(input: String, limit: Int, expected: String) {
        #expect(QuickLookSummary.truncated(input, limit: limit) == expected)
    }
}
