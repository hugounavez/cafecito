import SwiftUI

struct FindCommands: View {
    @FocusedValue(\.terminalFind) private var find

    var body: some View {
        Button("Find…") { find?.show() }
            .keyboardShortcut("f", modifiers: .command)
            .disabled(find == nil)
        Button("Find Next") { find?.step(forward: true) }
            .keyboardShortcut("g", modifiers: .command)
            .disabled(find == nil)
        Button("Find Previous") { find?.step(forward: false) }
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .disabled(find == nil)
    }
}

extension FocusedValues {
    @Entry var terminalFind: TerminalFind?
}
