import Foundation
import Testing

@testable import CafecitoCore

struct CheckpointNamingTests {
    // 2023-11-14 22:13:20 UTC
    private static let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func normalizedLabelCollapsesWhitespaceAndNewlines() {
        #expect(CheckpointNaming.normalizedLabel("  fix\tthe\n\n  bug   here  ") == "fix the bug here")
    }

    @Test func normalizedLabelMapsControlCharactersToSpaces() {
        #expect(CheckpointNaming.normalizedLabel("a\u{0007}\u{001B}b") == "a b")
    }

    @Test func normalizedLabelCapsAtMaxLabelLength() {
        let raw = String(repeating: "x", count: 120)
        #expect(CheckpointNaming.normalizedLabel(raw) == String(repeating: "x", count: 100))
    }

    @Test func normalizedLabelEmptyFallsBackToDefault() {
        #expect(CheckpointNaming.normalizedLabel("") == "Checkpoint")
        #expect(CheckpointNaming.normalizedLabel(" \n\t ") == "Checkpoint")
    }

    @Test func slugKeepsLowercasedAlphanumericsAndCollapsesOtherRuns() {
        #expect(CheckpointNaming.slug("Hello, World! 42") == "hello-world-42")
        #expect(CheckpointNaming.slug("  --café,,  ") == "cafe")
    }

    @Test func slugCapsAtMaxSlugLength() {
        let raw = String(repeating: "k", count: 45)
        #expect(CheckpointNaming.slug(raw) == String(repeating: "k", count: 40))
    }

    @Test func slugNonAsciiOnlyReturnsEmpty() {
        #expect(CheckpointNaming.slug("你好") == "")
        #expect(CheckpointNaming.slug("🎉✨") == "")
    }

    @Test func tagNameFormatsUTCDateAndSlug() {
        #expect(
            CheckpointNaming.tagName(label: "Fix login bug", at: Self.fixedDate)
                == "cafecito/checkpoint/20231114-221320-fix-login-bug"
        )
    }

    @Test func tagNameAppendsAttemptWhenGreaterThanOne() {
        #expect(
            CheckpointNaming.tagName(label: "Fix login bug", at: Self.fixedDate, attempt: 3)
                == "cafecito/checkpoint/20231114-221320-fix-login-bug-3"
        )
    }

    @Test func tagNameOmitsSlugWhenLabelHasNoAsciiAlphanumerics() {
        #expect(
            CheckpointNaming.tagName(label: "你好", at: Self.fixedDate)
                == "cafecito/checkpoint/20231114-221320"
        )
    }
}