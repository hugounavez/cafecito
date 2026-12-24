import SwiftUI

struct NewTabCommands: View {
    @FocusedValue(\.newTab) private var newTab
    @FocusedValue(\.newTabInCurrentFolder) private var newTabInCurrentFolder
    @FocusedValue(\.runClaude) private var runClaude

    var body: some View {
        Button("New Tab") { newTab?() }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(newTab == nil)
        Button("New Tab in Current Folder") { newTabInCurrentFolder?() }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            .disabled(newTabInCurrentFolder == nil)
        Button("Run Claude with Activity") { runClaude?() }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(runClaude == nil)
    }
}

extension FocusedValues {
    @Entry var newTab: (() -> Void)?
    @Entry var newTabInCurrentFolder: (() -> Void)?
    @Entry var runClaude: (() -> Void)?
}
