public enum WorktreeSelection {
    public enum Direction {
        case up
        case down
    }

    public static func initial(disabled: [Bool], preferred: Int?) -> Int? {
        if let preferred, disabled.indices.contains(preferred), !disabled[preferred] {
            return preferred
        }
        return disabled.firstIndex(of: false)
    }

    public static func move(from index: Int?, direction: Direction, disabled: [Bool]) -> Int? {
        guard let index, disabled.indices.contains(index), !disabled[index] else {
            return switch direction {
            case .up: disabled.lastIndex(of: false)
            case .down: initial(disabled: disabled, preferred: nil)
            }
        }
        return switch direction {
        case .up: disabled[..<index].lastIndex(of: false) ?? index
        case .down: disabled.dropFirst(index + 1).firstIndex(of: false) ?? index
        }
    }
}
