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

    public func isSelected(_ id: ID) -> Bool {
        selected == id
    }
}
