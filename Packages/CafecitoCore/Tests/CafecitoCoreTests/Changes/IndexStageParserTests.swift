import CafecitoCore
import Foundation
import Testing

struct IndexStageParserTests {
    @Test func `selects all present stages by raw path`() throws {
        let path = GitPath(bytes: [97, 32, 9, 10, 255])
        for stages in [[1, 2, 3], [2, 3], [1, 3], [1, 2]] {
            var data = Data()
            for stage in stages {
                data.append(contentsOf: "100644 \(String(repeating: "a", count: 64)) \(stage)\t".utf8)
                data.append(contentsOf: path.bytes + [0])
            }
            let entries = try IndexStageParser.parse(data)
            #expect(entries.map(\.stage) == stages)
            #expect(entries.allSatisfy { $0.path == path && $0.objectID.count == 64 })
            #expect(Set(IndexStageParser.stages(for: path, in: entries).keys) == Set(stages))
        }
    }

    @Test func `rejects malformed records and accepts empty output`() throws {
        let oid = String(repeating: "a", count: 40)
        for record in ["100644 \(oid) 1\tf", "100648 \(oid) 1\tf\0", "100644 x 1\tf\0",
                       "100644 \(oid) 4\tf\0", "100644 \(oid) 1\0", "\0"]
        {
            #expect(throws: GitError.unexpectedOutput) { try IndexStageParser.parse(Data(record.utf8)) }
        }
        #expect(try IndexStageParser.parse(Data()) == [])
        let valid = try IndexStageParser.parse(Data("100644 \(oid) 1\tf\0".utf8))
        #expect(valid == [IndexStageEntry(mode: "100644", objectID: oid, stage: 1, path: GitPath("f"))])
    }
}
