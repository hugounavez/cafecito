import SwiftUI

struct PaneFocusCommand: View {
    @FocusedBinding(\.paneSwitchRequests) private var paneSwitchRequests

    var body: some View {
        Button("Switch Between Terminal and Activity") {
            paneSwitchRequests? += 1
        }
        .keyboardShortcut("a", modifiers: [.command, .option])
        .disabled(paneSwitchRequests == nil)
    }
}

extension FocusedValues {
    @Entry var paneSwitchRequests: Binding<Int>?
}
