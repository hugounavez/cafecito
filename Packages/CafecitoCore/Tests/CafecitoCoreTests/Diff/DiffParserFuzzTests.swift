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
                        if case .truncatedHunk(_, let header) = warning { return header == hunk.header }
                        return false
                    })
                }
            }
        }
    }

    @Test func everyByteCut() {
        let bytes = Array(DiffFixtures.multi.utf8)
        for offset in 0...bytes.count {
            check(String(decoding: bytes.prefix(offset), as: UTF8.self))
        }
    }

    @Test func lineBoundaryCuts() {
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
    func realFixtureCuts(_ fixture: String) {
        let bytes = Array(fixture.utf8)
        for offset in 0...bytes.count {
            check(Data(bytes.prefix(offset)))
        }
        for index in bytes.indices where bytes[index] == 10 {
            check(Data(bytes.prefix(index + 1)))
        }
    }

    @Test func randomMutations() {
        let original = Array(DiffFixtures.multi.utf8)
        var generator = SplitMix64(state: 42)
        for _ in 0..<2000 {
            var bytes = original
            for _ in 0..<Int(generator.next() % 20 + 1) {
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
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
}
