import CafecitoCore
import SwiftUI

struct WorktreePickerSheet: View {
    let worktrees: [Worktree]
    let onChoose: (Worktree) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Choose a worktree")
                .font(.headline)
            List(worktrees) { worktree in
                Button {
                    onChoose(worktree)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(worktree.displayTitle)
                        Text(worktree.path)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if let reason = worktree.unavailableReason {
                            Text(reason)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(worktree.unavailableReason != nil)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessibilityLabel(for: worktree))
                .accessibilityHint("Opens a new tab in this worktree")
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding()
        .frame(minWidth: 440, minHeight: 300)
    }

    private func accessibilityLabel(for worktree: Worktree) -> String {
        let label = "\(worktree.displayTitle), \(worktree.path)"
        if let reason = worktree.unavailableReason {
            return "\(label), unavailable: \(reason)"
        }
        return label
    }
}
