import CafecitoCore
import Testing

@Suite("GridFocus")
struct GridFocusTests {
    @Test func `column count accounts for spacing and padding`() {
        #expect(GridFocus.columnCount(width: 565, minimumItemWidth: 260, spacing: 14, padding: 16) == 1)
        #expect(GridFocus.columnCount(width: 566, minimumItemWidth: 260, spacing: 14, padding: 16) == 2)
        #expect(GridFocus.columnCount(width: 840, minimumItemWidth: 260, spacing: 14, padding: 16) == 3)
    }

    @Test func `column count is at least one for invalid or narrow widths`() {
        for width in [0, -100, 100, .nan, .infinity, -.infinity] as [Double] {
            #expect(GridFocus.columnCount(width: width, minimumItemWidth: 260, spacing: 14, padding: 16) == 1)
        }
        #expect(GridFocus.columnCount(width: 800, minimumItemWidth: 0, spacing: 0, padding: 16) == 1)
        #expect(GridFocus.columnCount(width: 800, minimumItemWidth: -20, spacing: 14, padding: 16) == 1)
        #expect(GridFocus.columnCount(width: 800, minimumItemWidth: 260, spacing: .nan, padding: 16) == 1)
        #expect(GridFocus.columnCount(width: 800, minimumItemWidth: 260, spacing: 14, padding: .nan) == 1)
        #expect(GridFocus.columnCount(width: .greatestFiniteMagnitude, minimumItemWidth: 1, spacing: 0, padding: 0) == Int.max)
    }

    @Test func `horizontal movement advances one item across rows`() {
        #expect(GridFocus.move(from: 3, by: .left, count: 8, columns: 3) == 2)
        #expect(GridFocus.move(from: 2, by: .right, count: 8, columns: 3) == 3)
    }

    @Test func `vertical movement advances one row`() {
        #expect(GridFocus.move(from: 4, by: .up, count: 8, columns: 3) == 1)
        #expect(GridFocus.move(from: 4, by: .down, count: 8, columns: 3) == 7)
    }

    @Test func `movement stays in the grid including an incomplete last row`() {
        #expect(GridFocus.move(from: 0, by: .left, count: 8, columns: 3) == 0)
        #expect(GridFocus.move(from: 7, by: .right, count: 8, columns: 3) == 7)
        #expect(GridFocus.move(from: 1, by: .up, count: 8, columns: 3) == 1)
        #expect(GridFocus.move(from: 5, by: .down, count: 8, columns: 3) == 5)
    }

    @Test func `movement clamps an invalid current index`() {
        #expect(GridFocus.move(from: -1, by: .left, count: 8, columns: 3) == 0)
        #expect(GridFocus.move(from: 10, by: .right, count: 8, columns: 3) == 7)
    }

    @Test func `empty grids and invalid column counts are safe`() {
        #expect(GridFocus.move(from: 3, by: .down, count: 0, columns: 3) == 0)
        #expect(GridFocus.move(from: 3, by: .down, count: -1, columns: 3) == 0)
        #expect(GridFocus.move(from: 3, by: .up, count: 8, columns: 0) == 2)
        #expect(GridFocus.move(from: 3, by: .down, count: 8, columns: -1) == 4)
        #expect(GridFocus.move(from: 1, by: .down, count: 8, columns: Int.max) == 1)
    }
}
