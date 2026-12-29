import SwiftUI

struct FindBar: View {
    @Bindable var find: TerminalFind
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("Find", text: $find.query)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Find in terminal")
                .focused($isFocused)
                .onKeyPress(keys: [.return]) { press in
                    if press.modifiers.contains(.shift) {
                        find.previous()
                    } else {
                        find.next()
                    }
                    return .handled
                }
            Text(find.status)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize()
                .accessibilityHidden(find.status.isEmpty)
            Button("Previous match", systemImage: "chevron.up") { find.previous() }
                .help("Previous match (Shift-Command-G)")
            Button("Next match", systemImage: "chevron.down") { find.next() }
                .help("Next match (Command-G)")
            Button("Close find bar", systemImage: "xmark") { find.close() }
                .help("Close (Esc)")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(8)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
        .onAppear(perform: focusIfRequested)
        .onChange(of: find.focusRequests, focusIfRequested)
        .onChange(of: find.query) { find.queryChanged() }
        .onExitCommand { find.close() }
    }

    private func focusIfRequested() {
        guard find.wantsFocus else { return }
        isFocused = true
        find.focusHandled()
    }
}
