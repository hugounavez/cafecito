import CafecitoCore
import SwiftUI

struct RemoveWorktreeSheet: View {
    let store: WorktreeActionsStore
    let confirmation: WorktreeRemoveConfirmation
    let liveTabs: () -> [FleetTab]
    @FocusState private var nameFocused: Bool
    @State private var typedName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(confirmation.title)
                .font(.headline)
            ScrollView {
                Text(confirmation.message)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 240)
            if confirmation.requiresTypedName {
                TextField(confirmation.typedNamePrompt, text: $typedName, prompt: Text(confirmation.typedNamePrompt))
                    .accessibilityLabel(confirmation.typedNamePrompt)
                    .focused($nameFocused)
            }
            if let failure = store.removeFailure {
                Text(failure.message)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
            HStack {
                if store.isRunning {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Removing worktree")
                }
                Spacer()
                Button("Cancel", action: store.cancelRemove)
                    .keyboardShortcut(.defaultAction)
                Button(confirmation.confirmTitle, role: .destructive) {
                    Task { await store.confirmRemove(typedName: typedName, liveTabs: liveTabs()) }
                }
                .disabled(confirmation.requiresTypedName && !confirmation.accepts(typedName: typedName))
            }
        }
        .disabled(store.isRunning)
        .interactiveDismissDisabled(store.isRunning)
        .onAppear { nameFocused = confirmation.requiresTypedName }
        .onExitCommand { store.cancelRemove() }
        .padding(20)
        .frame(width: 540)
    }
}
