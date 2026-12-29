public struct LineDiff: Equatable, Sendable {
    public static let defaultCellLimit = 4_000_000

    public let addedIndices: Set<Int>
    public let removedCount: Int

    public init(addedIndices: Set<Int>, removedCount: Int) {
        self.addedIndices = addedIndices
        self.removedCount = removedCount
    }

    /// Lines of `new` that are not in a longest common subsequence with `old`, and how many lines of `old` are gone.
    /// Returns nil when the middle part would need more than `cellLimit` table cells.
    public static func compare(old: [String], new: [String], cellLimit: Int = defaultCellLimit) -> LineDiff? {
        var start = 0
        while start < old.count, start < new.count, old[start] == new[start] { start += 1 }
        var oldEnd = old.count
        var newEnd = new.count
        while oldEnd > start, newEnd > start, old[oldEnd - 1] == new[newEnd - 1] {
            oldEnd -= 1
            newEnd -= 1
        }
        let rows = oldEnd - start
        let columns = newEnd - start
        if rows == 0 || columns == 0 {
            return LineDiff(addedIndices: Set(start ..< newEnd), removedCount: rows)
        }
        let (cells, overflow) = (rows + 1).multipliedReportingOverflow(by: columns + 1)
        guard !overflow, cells <= cellLimit else { return nil }

        let width = columns + 1
        var table = [Int32](repeating: 0, count: cells)
        for i in stride(from: rows - 1, through: 0, by: -1) {
            for j in stride(from: columns - 1, through: 0, by: -1) {
                table[i * width + j] = old[start + i] == new[start + j]
                    ? table[(i + 1) * width + j + 1] + 1
                    : max(table[(i + 1) * width + j], table[i * width + j + 1])
            }
        }
        var added = Set<Int>()
        var removed = 0
        var i = 0
        var j = 0
        while i < rows, j < columns {
            if old[start + i] == new[start + j] {
                i += 1
                j += 1
            } else if table[(i + 1) * width + j] >= table[i * width + j + 1] {
                removed += 1
                i += 1
            } else {
                added.insert(start + j)
                j += 1
            }
        }
        removed += rows - i
        while j < columns {
            added.insert(start + j)
            j += 1
        }
        return LineDiff(addedIndices: added, removedCount: removed)
    }
}
