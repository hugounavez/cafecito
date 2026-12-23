import SwiftUI

struct CloseTabCommand: View {
    @FocusedValue(\.closeTab) private var closeTab

    var body: some View {
        Button(closeTab == nil ? "Close Window" : "Close Tab") {
            if let closeTab {
                closeTab()
            } else {
                NSApp.keyWindow?.performClose(nil)
            }
        }
        .keyboardShortcut("w", modifiers: .command)
    }
}

extension FocusedValues {
    @Entry var closeTab: (() -> Void)?
}
