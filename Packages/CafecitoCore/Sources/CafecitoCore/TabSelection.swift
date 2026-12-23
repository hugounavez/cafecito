import Foundation

public struct TabSelection<ID: Hashable & Sendable>: Sendable, Equatable {
    private var ids: [ID] = []
    public var selected: ID?

    public init() {}

    public var count: Int {
        ids.count
    }

    public var nextTitle: String {
        "tab \(ids.count + 1)"
    }

    public mutating func add(_ id: ID) {
        ids.append(id)
        selected = id
    }

    public mutating func remove(_ id: ID) {
        guard let index = ids.firstIndex(of: id) else { return }
        ids.remove(at: index)
        guard selected == id else { return }
        selected = ids.indices.contains(index) ? ids[index] : ids.last
    }

    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        ids = ids.moved(fromOffsets: source, toOffset: destination)
    }

    public func isSelected(_ id: ID) -> Bool {
        selected == id
    }
}
