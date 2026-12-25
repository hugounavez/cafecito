import CafecitoCore
import SwiftUI

struct CheckpointsPanel: View {
    let store: CheckpointsStore
    let folder: URL?
    let uncommittedCount: Int?
    let isBusy: Bool
    let onNew: () -> Void
    let onRollBack: (Checkpoint) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Checkpoints")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if store.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Loading checkpoints")
                }
                Button("New Checkpoint…", action: onNew)
                    .disabled(folder == nil || store.isCreating)
            }
            Text(CheckpointText.scope)
                .font(.callout)
                .foregroundStyle(.secondary)
            if let note = uncommittedCount.flatMap(CheckpointText.dirtyNote(count:)) {
                Label(note, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }
            if let count = uncommittedCount, count > 0 {
                Text("Roll Back is unavailable until these changes are committed, stashed or discarded.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(16)
        .frame(width: 440)
    }

    @ViewBuilder
    private var content: some View {
        if let failure = store.loadFailure {
            HStack(alignment: .top) {
                Label(failure.message, systemImage: "exclamationmark.triangle")
                    .textSelection(.enabled)
                Spacer()
                Button("Retry") { store.load(folder: folder) }
            }
        } else if let list = store.list {
            if list.checkpoints.isEmpty {
                Text("No checkpoints yet.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(list.checkpoints) { checkpoint in
                            CheckpointRow(
                                checkpoint: checkpoint,
                                rollbackBlock: RollbackPlan.availability(of: checkpoint, uncommittedCount: uncommittedCount),
                                isBusy: isBusy || store.isRollingBack,
                                onRollBack: { onRollBack(checkpoint) },
                            )
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
            if let note = list.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } else if !store.isLoading {
            Text("Checkpoints are not available for this folder.")
                .foregroundStyle(.secondary)
        }
    }
}

private struct CheckpointRow: View {
    let checkpoint: Checkpoint
    let rollbackBlock: RollbackRefusal?
    let isBusy: Bool
    let onRollBack: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(checkpoint.label)
                        .fontWeight(.medium)
                        .lineLimit(2)
                    Spacer()
                    Text(checkpoint.createdAt, style: .relative)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help(checkpoint.createdAt.formatted(date: .complete, time: .standard))
                }
                Text("\(checkpoint.shortCommit) · \(checkpoint.branchText) · \(checkpoint.reachText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let note = checkpoint.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(checkpoint.accessibilityLabel)
            Button("Roll Back…", role: .destructive, action: onRollBack)
                .controlSize(.small)
                .disabled(rollbackBlock != nil || isBusy)
                .help(rollbackBlock?.message ?? "Move the current branch back to this checkpoint. The old position is kept as a tag.")
                .accessibilityLabel("Roll back to \(checkpoint.label)")
                .accessibilityHint(rollbackBlock?.message ?? (isBusy ? "Unavailable while another operation is running" : "Asks for confirmation first"))
        }
    }
}
