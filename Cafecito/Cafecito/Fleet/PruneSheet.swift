import CafecitoCore
import SwiftUI

struct PruneSheet: View {
    let store: WorktreeActionsStore
    let confirmation: WorktreePruneConfirmation

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(confirmation.title)
                .font(.headline)
            ScrollView {
                Text(confirmation.message)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 220)
            if let failure = store.pruneFailure {
                Text(failure.message)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
            HStack {
                if store.isRunning {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Pruning worktrees")
                }
                Spacer()
                Button("Cancel", action: store.cancelPrune)
                    .keyboardShortcut(.defaultAction)
                Button("Prune", role: .destructive) {
                    Task { await store.confirmPrune() }
                }
            }
        }
        .disabled(store.isRunning)
        .interactiveDismissDisabled(store.isRunning)
        .onExitCommand { store.cancelPrune() }
        .padding(20)
        .frame(width: 540)
    }
}
