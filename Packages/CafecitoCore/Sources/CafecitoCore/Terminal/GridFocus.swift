public enum GridFocus {
    public enum Step {
        case left
        case right
        case up
        case down
    }

    public static func columnCount(width: Double, minimumItemWidth: Double, spacing: Double, padding: Double) -> Int {
        let itemStride = minimumItemWidth + spacing
        guard itemStride > 0 else { return 1 }
        let columns = ((width - 2 * padding + spacing) / itemStride).rounded(.down)
        guard columns.isFinite, columns >= 1 else { return 1 }
        return Int(exactly: columns) ?? Int.max
    }

    public static func move(from index: Int, by step: Step, count: Int, columns: Int) -> Int {
        guard count > 0 else { return 0 }
        let current = min(max(index, 0), count - 1)
        let columns = max(columns, 1)
        let delta = switch step {
        case .left: -1
        case .right: 1
        case .up: -columns
        case .down: columns
        }
        let (target, overflow) = current.addingReportingOverflow(delta)
        guard !overflow, (0 ..< count).contains(target) else { return current }
        return target
    }
}
