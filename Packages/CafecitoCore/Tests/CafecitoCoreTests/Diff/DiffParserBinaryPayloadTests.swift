import CafecitoCore
import Foundation
import Testing

struct DiffParserBinaryPayloadTests {
    @Test func `payload isolation`() throws {
        let text = """
        diff --git a/x b/x
        old mode 100644
        new mode 100755
        GIT binary patch
        literal 12
        +payload
        -payload
        @@ -1 +1 @@
        diff--git-looking
        literal 999
        --- a/wrong

        delta 3
        +payload
        diff --git a/y b/y
        @@ -1 +1 @@
        -a
        +b
        """
        let result = DiffParser.parseWithWarnings(text)
        #expect(result.warnings.isEmpty)
        #expect(result.files.count == 2)
        let file = try #require(result.files.first)
        #expect(file.path == "x")
        #expect(file.kind == .modified)
        #expect(file.isBinary)
        #expect(file.hunks.isEmpty)
        #expect(file.binarySizes == BinarySizes(old: nil, new: 12))
        #expect(result.files.last?.addedCount == 1)
    }

    @Test func `mixed quoted paths`() {
        let text = #"""
        diff --git a/old name "b/new\tname"
        Binary files a/old name and "b/new\tname" differ
        diff --git "a/old\tname" b/new name
        Binary files "a/old\tname" and b/new name differ
        """#
        let result = DiffParser.parseWithWarnings(text)
        #expect(result.warnings.isEmpty)
        #expect(result.files.map(\.oldPath) == ["old name", "old\tname"])
        #expect(result.files.map(\.newPath) == ["new\tname", "new name"])
        #expect(result.files.filter { $0.isBinary }.count == 2)
    }

    @Test(arguments: ["", "literal", "literal 999999999999999999999999", "delta 5\nabc\n\nliteral", "@@ -1 +1 @@\n+abc"])
    func truncated(_ payload: String) {
        let result = DiffParser.parseWithWarnings(Data(("diff --git a/x b/x\nGIT binary patch\n" + payload).utf8))
        #expect(result.warnings.isEmpty)
        #expect(result.files.first?.isBinary == true)
        #expect(result.files.first?.hunks.isEmpty == true)
        #expect(result.files.first?.binarySizes == nil)
    }
}

struct DiffParserHostileHeaderTests {
    @Test func `repeated binary delimiters finish quickly`() {
        let text = "diff --git a/x b/x\nBinary files /dev/null" + String(repeating: " and b/", count: 20000) + " differ\n"
        let start = ContinuousClock.now
        _ = DiffParser.parseWithWarnings(text)
        #expect(ContinuousClock.now - start < .seconds(2))
    }
}
