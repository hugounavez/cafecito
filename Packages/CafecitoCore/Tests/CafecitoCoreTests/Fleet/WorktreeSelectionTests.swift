import CafecitoCore
import Testing

@Suite("WorktreeSelection")
struct WorktreeSelectionTests {
    @Test func `initial selection prefers an enabled preferred row`() {
        #expect(WorktreeSelection.initial(disabled: [false, true, false], preferred: 2) == 2)
    }

    @Test func `invalid preferences fall back to the first enabled row`() {
        for preferred in [nil, -1, 0, 3] as [Int?] {
            #expect(WorktreeSelection.initial(disabled: [true, false, false], preferred: preferred) == 1)
        }
    }

    @Test func `movement skips disabled rows`() {
        let disabled = [true, false, true, true, false, true]
        #expect(WorktreeSelection.move(from: 1, direction: .down, disabled: disabled) == 4)
        #expect(WorktreeSelection.move(from: 4, direction: .up, disabled: disabled) == 1)
    }

    @Test func `movement stops at the ends without wrapping`() {
        let disabled = [true, false, false, true]
        #expect(WorktreeSelection.move(from: 1, direction: .up, disabled: disabled) == 1)
        #expect(WorktreeSelection.move(from: 2, direction: .down, disabled: disabled) == 2)
    }

    @Test func `missing or invalid selection starts at the enabled end in its direction`() {
        let disabled = [true, false, true, false, true]
        for index in [nil, -1, 2, 5] as [Int?] {
            #expect(WorktreeSelection.move(from: index, direction: .down, disabled: disabled) == 1)
            #expect(WorktreeSelection.move(from: index, direction: .up, disabled: disabled) == 3)
        }
    }

    @Test func `all disabled and empty lists have no selection`() {
        for disabled in [[true, true], []] {
            #expect(WorktreeSelection.initial(disabled: disabled, preferred: 0) == nil)
            #expect(WorktreeSelection.move(from: 0, direction: .up, disabled: disabled) == nil)
            #expect(WorktreeSelection.move(from: nil, direction: .down, disabled: disabled) == nil)
        }
    }

    @Test func `a single enabled row cannot move up or down`() {
        #expect(WorktreeSelection.move(from: 0, direction: .up, disabled: [false]) == 0)
        #expect(WorktreeSelection.move(from: 0, direction: .down, disabled: [false]) == 0)
    }

    @Test func `movement stays on enabled rows across list sizes`() {
        let cases: [(disabled: [Bool], from: Int, direction: WorktreeSelection.Direction, expected: Int?)] = [
            ([false], 0, .down, 0),
            ([true, false], 1, .up, 1),
            ([false, true], 0, .down, 0),
            ([true, false, false], 1, .down, 2),
            ([false, false, true, false], 3, .up, 1),
            ([true, false, true, false, true], 1, .down, 3),
        ]
        for (disabled, from, direction, expected) in cases {
            #expect(WorktreeSelection.move(from: from, direction: direction, disabled: disabled) == expected)
        }
    }
}
