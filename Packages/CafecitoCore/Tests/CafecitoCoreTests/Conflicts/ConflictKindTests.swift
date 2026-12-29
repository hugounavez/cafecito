import CafecitoCore
import Testing

struct ConflictKindTests {
    @Test func `maps porcelain conflict codes`() {
        let cases: [(String, ConflictKind)] = [
            ("UU", .bothModified), ("AA", .bothAdded), ("DD", .bothDeleted),
            ("AU", .addedByUs), ("UA", .addedByThem), ("DU", .deletedByUs), ("UD", .deletedByThem),
        ]
        for (code, kind) in cases {
            let entry = StatusEntry(path: "file", originalPath: nil,
                                    index: StatusCode(rawValue: code.first ?? " "),
                                    worktree: StatusCode(rawValue: code.last ?? " "))
            #expect(ConflictKind(entry: entry) == kind)
        }
        #expect(ConflictKind(index: .modified, worktree: .unmodified) == nil)
    }
}
