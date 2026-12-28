import CafecitoCore
import Foundation
import Testing

struct ConflictContentClassifierTests {
    @Test func `preserves exact text and flags`() {
        for (text, crlf, newline) in [("a\r\nb\r\n", true, true), ("a\nb", false, false), ("", false, false)] {
            #expect(ConflictContentClassifier.classify(Data(text.utf8)) ==
                .text(text, ConflictTextFlags(isLossy: false, usesCRLF: crlf, endsWithNewline: newline)))
        }
        #expect(ConflictContentClassifier.classify(Data([255])) ==
            .text("�", ConflictTextFlags(isLossy: true, usesCRLF: false, endsWithNewline: false)))
    }

    @Test func `preserves a leading UTF-8 BOM`() {
        let bytes: [UInt8] = [0xEF, 0xBB, 0xBF, 65]
        guard case .text(let text, let flags) = ConflictContentClassifier.classify(Data(bytes)) else {
            Issue.record("Expected text")
            return
        }
        #expect(Array(text.utf8) == bytes)
        #expect(!flags.isLossy)
    }

    @Test func `checks first 8192 bytes for binary content`() {
        #expect(ConflictContentClassifier.classify(Data(repeating: 65, count: 8191) + Data([0])) == .binary(size: 8192))
        let text = String(repeating: "A", count: 8192) + "\0"
        #expect(ConflictContentClassifier.classify(Data(text.utf8)) ==
            .text(text, ConflictTextFlags(isLossy: false, usesCRLF: false, endsWithNewline: false)))
    }
}
