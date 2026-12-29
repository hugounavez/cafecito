public enum DetailMode: Sendable, Equatable {
    case terminal, overview, timeline, changes, fleet
}

public struct DetailModeState: Sendable, Equatable {
    public private(set) var mode: DetailMode = .terminal
    private var keepsChangesForTabSwitch = false

    public init() {}

    public mutating func show(_ mode: DetailMode) {
        self.mode = mode
        keepsChangesForTabSwitch = false
    }

    /// Selecting the event's tab fires a selection change that would otherwise return to the terminal.
    public mutating func openChangesFromInspector(switchingTab: Bool) {
        show(.changes)
        keepsChangesForTabSwitch = switchingTab
    }

    public mutating func cardOpened() {
        show(.terminal)
    }

    public mutating func sidebarClicked() {
        show(.terminal)
    }

    public mutating func selectionChanged(previousTabClosed: Bool) {
        if keepsChangesForTabSwitch {
            keepsChangesForTabSwitch = false
            return
        }
        guard !previousTabClosed else { return }
        show(.terminal)
    }
}
