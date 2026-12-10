import Foundation

struct JSONLineSplitter {
    private var pending = Data()

    mutating func append(_ chunk: Data) -> [Data] {
        pending.append(chunk)
        guard let lastNewline = pending.lastIndex(of: 0x0A) else { return [] }
        let lines = pending[...lastNewline].split(separator: 0x0A).map { Data($0) }
        pending.removeSubrange(...lastNewline)
        return lines
    }

    mutating func reset() {
        pending.removeAll()
    }
}
