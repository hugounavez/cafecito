import CafecitoCore
import Foundation
import Testing

struct DiffParserFuzzTests {
    private func check(_ text: String) {
        check(Data(text.utf8))
    }

    private func check(_ data: Data) {
        let result = DiffParser.parseWithWarnings(data)
        for file in result.files {
            #expect(!file.isBinary || file.hunks.isEmpty)
            for hunk in file.hunks {
                let context = hunk.lines.filter { $0.kind == .context }.count
                let old = context + hunk.removedCount
                let new = context + hunk.addedCount
                #expect(old <= hunk.oldCount)
                #expect(new <= hunk.newCount)
                if old != hunk.oldCount || new != hunk.newCount {
                    #expect(result.warnings.contains { warning in
                        if case let .truncatedHunk(_, header) = warning { return header == hunk.header }
                        return false
                    })
                }
            }
        }
    }

    @Test func `every byte cut`() {
        let bytes = Array(DiffFixtures.multi.utf8)
        for offset in 0 ... bytes.count {
            check(String(decoding: bytes.prefix(offset), as: UTF8.self))
        }
    }

    @Test func `line boundary cuts`() {
        let bytes = Array(DiffFixtures.multi.utf8)
        for index in bytes.indices where bytes[index] == 10 {
            check(String(decoding: bytes.prefix(index + 1), as: UTF8.self))
        }
    }

    @Test(arguments: [
        RealDiffFixtures.defaultOutput, RealDiffFixtures.binaryOutput,
        RealDiffFixtures.unquotedUnicode, RealDiffFixtures.copyDetection,
        RealDiffFixtures.combinedConflict, RealDiffFixtures.submoduleChange,
        RealDiffFixtures.submoduleRemoval, RealDiffFixtures.invalidUTF8Path,
    ])
    func `real fixture cuts`(_ fixture: String) {
        let bytes = Array(fixture.utf8)
        for offset in 0 ... bytes.count {
            check(Data(bytes.prefix(offset)))
        }
        for index in bytes.indices where bytes[index] == 10 {
            check(Data(bytes.prefix(index + 1)))
        }
    }

    @Test func `random mutations`() {
        let original = Array(DiffFixtures.multi.utf8)
        var generator = SplitMix64(state: 42)
        for _ in 0 ..< 2000 {
            var bytes = original
            for _ in 0 ..< Int(generator.next() % 20 + 1) {
                let index = Int(generator.next() % UInt64(bytes.count))
                bytes[index] = UInt8(truncatingIfNeeded: generator.next())
            }
            check(Data(bytes))
        }
    }
}

private struct SplitMix64 {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
