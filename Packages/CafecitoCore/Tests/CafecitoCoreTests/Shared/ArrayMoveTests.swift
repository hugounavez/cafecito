import CafecitoCore
import Foundation
import Testing

@Suite("Array move")
struct ArrayMoveTests {
    @Test func `moving down uses the original destination index`() {
        #expect([1, 2, 3, 4].moved(fromOffsets: [0], toOffset: 3) == [2, 3, 1, 4])
    }

    @Test func `moving up uses the original destination index`() {
        #expect([1, 2, 3, 4].moved(fromOffsets: [3], toOffset: 1) == [1, 4, 2, 3])
    }

    @Test func `moving multiple indices preserves their relative order`() {
        #expect([1, 2, 3, 4, 5].moved(fromOffsets: [0, 3], toOffset: 3) == [2, 3, 1, 4, 5])
    }

    @Test func `moving to the end appends the items`() {
        #expect([1, 2, 3].moved(fromOffsets: [0], toOffset: 3) == [2, 3, 1])
    }

    @Test func `moving to zero prepends the items`() {
        #expect([1, 2, 3].moved(fromOffsets: [2], toOffset: 0) == [3, 1, 2])
    }

    @Test func `out of range destinations are clamped`() {
        #expect([1, 2, 3].moved(fromOffsets: [1], toOffset: 99) == [1, 3, 2])
        #expect([1, 2, 3].moved(fromOffsets: [1], toOffset: -1) == [2, 1, 3])
    }

    @Test func `out of range source indices are ignored`() {
        #expect([1, 2, 3].moved(fromOffsets: [0, 99], toOffset: 3) == [2, 3, 1])
        #expect([1, 2, 3].moved(fromOffsets: [99], toOffset: 0) == [1, 2, 3])
    }

    @Test func `an empty source changes nothing`() {
        #expect([1, 2, 3].moved(fromOffsets: [], toOffset: 3) == [1, 2, 3])
    }

    @Test func `moving in an empty array changes nothing`() {
        #expect([Int]().moved(fromOffsets: [0], toOffset: 1).isEmpty)
    }

    @Test func `moving onto the same position changes nothing`() {
        #expect([1, 2, 3].moved(fromOffsets: [1], toOffset: 1) == [1, 2, 3])
        #expect([1, 2, 3].moved(fromOffsets: [1], toOffset: 2) == [1, 2, 3])
        #expect([1, 2, 3].moved(fromOffsets: [0, 1], toOffset: 1) == [1, 2, 3])
    }
}
