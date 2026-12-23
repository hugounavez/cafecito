public enum DetailMode: Sendable, Equatable {
    case terminal, overview, timeline, changes, fleet
}

public struct DetailModeState: Sendable, Equatable {
    public private(set) var mode: DetailMode = .terminal

    public init() {}

    public mutating func show(_ mode: DetailMode) {
        self.mode = mode
    }

    public mutating func cardOpened() {
        show(.terminal)
    }

    public mutating func sidebarClicked() {
        show(.terminal)
    }

    public mutating func selectionChanged(previousTabClosed: Bool) {
        guard !previousTabClosed else { return }
        show(.terminal)
    }
}
