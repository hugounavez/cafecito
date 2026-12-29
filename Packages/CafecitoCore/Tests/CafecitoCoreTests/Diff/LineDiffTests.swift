import CafecitoCore
import Testing

@Suite("Line diff")
struct LineDiffTests {
    @Test func `identical arrays have no changes`() throws {
        let diff = try #require(LineDiff.compare(old: ["a", "b", "c"], new: ["a", "b", "c"]))
        #expect(diff.addedIndices.isEmpty)
        #expect(diff.removedCount == 0)
    }

    @Test func `both empty has no changes`() throws {
        let diff = try #require(LineDiff.compare(old: [], new: []))
        #expect(diff.addedIndices.isEmpty)
        #expect(diff.removedCount == 0)
    }

    @Test func `empty old means everything in new is added`() throws {
        let diff = try #require(LineDiff.compare(old: [], new: ["a", "b"]))
        #expect(diff.addedIndices == [0, 1])
        #expect(diff.removedCount == 0)
    }

    @Test func `empty new means everything in old is removed`() throws {
        let diff = try #require(LineDiff.compare(old: ["a", "b"], new: []))
        #expect(diff.addedIndices.isEmpty)
        #expect(diff.removedCount == 2)
    }

    @Test func `insertion in the middle marks the inserted line`() throws {
        let diff = try #require(LineDiff.compare(old: ["a", "c"], new: ["a", "b", "c"]))
        #expect(diff.addedIndices == [1])
        #expect(diff.removedCount == 0)
    }

    @Test func `deletion removes the line`() throws {
        let diff = try #require(LineDiff.compare(old: ["a", "b", "c"], new: ["a", "c"]))
        #expect(diff.addedIndices.isEmpty)
        #expect(diff.removedCount == 1)
    }

    @Test func `replacement adds and removes one line`() throws {
        let diff = try #require(LineDiff.compare(old: ["a", "b", "c"], new: ["a", "x", "c"]))
        #expect(diff.addedIndices == [1])
        #expect(diff.removedCount == 1)
    }

    @Test func `duplicates count only the extra lines`() throws {
        let diff = try #require(LineDiff.compare(old: ["a", "a"], new: ["a", "a", "a"]))
        #expect(diff.addedIndices.count == 1)
        #expect(diff.removedCount == 0)
    }

    @Test func `exceeding the cell limit returns nil`() {
        #expect(LineDiff.compare(old: ["a", "b", "c", "d"], new: ["w", "x", "y", "z"], cellLimit: 5) == nil)
    }
}

extension LineDiffTests {
    @Test func `interleaved changes keep the common lines`() throws {
        let diff = try #require(LineDiff.compare(old: ["a", "b", "c", "d", "e"], new: ["x", "b", "y", "d", "z", "e"]))
        #expect(diff.addedIndices == [0, 2, 4])
        #expect(diff.removedCount == 2)
    }

    @Test func `limit applies to the middle after trimming common ends`() throws {
        let big = (0 ..< 5000).map(String.init)
        #expect(LineDiff.compare(old: big, new: big, cellLimit: 1)?.addedIndices.isEmpty == true)
        var changed = big
        changed[2500] = "changed"
        let diff = try #require(LineDiff.compare(old: big, new: changed, cellLimit: 10))
        #expect(diff.addedIndices == [2500])
        #expect(diff.removedCount == 1)
    }
}
