@testable import CafecitoCore
import Foundation
import Testing

struct CheckpointNamingTests {
    /// 2023-11-14 22:13:20 UTC
    private static let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func `normalized label collapses whitespace and newlines`() {
        #expect(CheckpointNaming.normalizedLabel("  fix\tthe\n\n  bug   here  ") == "fix the bug here")
    }

    @Test func `normalized label maps control characters to spaces`() {
        #expect(CheckpointNaming.normalizedLabel("a\u{0007}\u{001B}b") == "a b")
    }

    @Test func `normalized label caps at max label length`() {
        let raw = String(repeating: "x", count: 120)
        #expect(CheckpointNaming.normalizedLabel(raw) == String(repeating: "x", count: 100))
    }

    @Test func `normalized label empty falls back to default`() {
        #expect(CheckpointNaming.normalizedLabel("") == "Checkpoint")
        #expect(CheckpointNaming.normalizedLabel(" \n\t ") == "Checkpoint")
    }

    @Test func `slug keeps lowercased alphanumerics and collapses other runs`() {
        #expect(CheckpointNaming.slug("Hello, World! 42") == "hello-world-42")
        #expect(CheckpointNaming.slug("  --café,,  ") == "cafe")
    }

    @Test func `slug caps at max slug length`() {
        let raw = String(repeating: "k", count: 45)
        #expect(CheckpointNaming.slug(raw) == String(repeating: "k", count: 40))
    }

    @Test func `slug non ascii only returns empty`() {
        #expect(CheckpointNaming.slug("你好") == "")
        #expect(CheckpointNaming.slug("🎉✨") == "")
    }

    @Test func `tag name formats UTC date and slug`() {
        #expect(
            CheckpointNaming.tagName(label: "Fix login bug", at: Self.fixedDate)
                == "cafecito/checkpoint/20231114-221320-fix-login-bug",
        )
    }

    @Test func `tag name appends attempt when greater than one`() {
        #expect(
            CheckpointNaming.tagName(label: "Fix login bug", at: Self.fixedDate, attempt: 3)
                == "cafecito/checkpoint/20231114-221320-fix-login-bug-3",
        )
    }

    @Test func `tag name omits slug when label has no ascii alphanumerics`() {
        #expect(
            CheckpointNaming.tagName(label: "你好", at: Self.fixedDate)
                == "cafecito/checkpoint/20231114-221320",
        )
    }
}
