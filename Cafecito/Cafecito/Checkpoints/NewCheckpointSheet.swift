import CafecitoCore
import SwiftUI

struct NewCheckpointSheet: View {
    let store: CheckpointsStore
    let folder: URL?
    let uncommittedCount: Int?
    let onClose: () -> Void
    @State private var label = ""
    @FocusState private var labelFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Checkpoint")
                .font(.headline)
            Text(CheckpointText.scope)
            if let note = uncommittedCount.flatMap(CheckpointText.dirtyNote(count:)) {
                Label(note, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            TextField("Label", text: $label, prompt: Text("\(CheckpointNaming.defaultLabel) (optional)"))
                .focused($labelFocused)
                .onSubmit(create)
            if let failure = store.createFailure {
                Label(failure.message, systemImage: "xmark.octagon")
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                    .accessibilityLabel("Checkpoint failed. \(failure.message)")
            }
            HStack {
                if store.isCreating {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Creating checkpoint")
                }
                Spacer()
                Button("Cancel", role: .cancel, action: onClose)
                    .keyboardShortcut(.cancelAction)
                    .disabled(store.isCreating)
                Button(store.createFailure == nil ? "Create" : "Retry", action: create)
                    .keyboardShortcut(.defaultAction)
                    .disabled(store.isCreating || folder == nil)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onChange(of: store.createFailure) { _, failure in
            if let failure {
                AccessibilityNotification.Announcement("Checkpoint failed. \(failure.message)").post()
            }
        }
        .onAppear {
            store.clearCreateFailure()
            labelFocused = true
        }
    }

    private func create() {
        guard !store.isCreating else { return }
        Task {
            if await store.create(label: label, folder: folder) { onClose() }
        }
    }
}
