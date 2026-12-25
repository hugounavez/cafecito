import Foundation

extension Array {
    public func moved(fromOffsets source: IndexSet, toOffset destination: Int) -> [Element] {
        let offsets = source.filter { indices.contains($0) }
        guard !offsets.isEmpty else { return self }

        let destination = Swift.min(Swift.max(destination, 0), count)
        let insertionIndex = destination - offsets.filter { $0 < destination }.count
        let moving = offsets.map { self[$0] }
        var remaining = indices.filter { !source.contains($0) }.map { self[$0] }
        remaining.insert(contentsOf: moving, at: insertionIndex)
        return remaining
    }
}
