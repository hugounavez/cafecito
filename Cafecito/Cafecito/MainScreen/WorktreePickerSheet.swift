import CafecitoCore
import SwiftUI

struct WorktreePickerSheet: View {
    let worktrees: [Worktree]
    let currentFolder: URL
    let onChoose: (Worktree) -> Void
    let onCancel: () -> Void
    @State private var selection: String?
    @FocusState private var listFocused: Bool

    private var disabled: [Bool] {
        worktrees.map { $0.unavailableReason != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Choose a worktree")
                .font(.headline)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(worktrees) { worktree in
                            row(for: worktree)
                        }
                    }
                }
                .focusable()
                .focused($listFocused)
                .accessibilityLabel("Worktrees")
                .onKeyPress(.upArrow) { move(.up) }
                .onKeyPress(.downArrow) { move(.down) }
                .onKeyPress(keys: [.return, .space]) { _ in
                    guard let worktree = worktrees.first(where: { $0.id == selection }),
                          worktree.unavailableReason == nil else { return .ignored }
                    onChoose(worktree)
                    return .handled
                }
                .onAppear(perform: selectInitialRow)
                .onChange(of: selection) {
                    if let selection { proxy.scrollTo(selection) }
                }
            }
            if disabled.allSatisfy({ $0 }) {
                Text("None of these worktrees can be opened. See the reasons above.")
                    .foregroundStyle(.secondary)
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

    private func row(for worktree: Worktree) -> some View {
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
            .padding(8)
            .background(selection == worktree.id ? Color.accentColor.opacity(0.2) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(worktree.unavailableReason != nil)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel(for: worktree))
        .accessibilityHint("Opens a new tab in this worktree")
        .accessibilityAddTraits(selection == worktree.id ? .isSelected : [])
    }

    private func selectInitialRow() {
        let preferredPath = WorktreeStartFolder.containing(
            folder: currentFolder.path,
            worktreePaths: worktrees.map(\.path),
        )
        let preferred = worktrees.firstIndex { $0.path == preferredPath }
        selection = WorktreeSelection.initial(disabled: disabled, preferred: preferred)
            .map { worktrees[$0].id }
        listFocused = selection != nil
    }

    private func move(_ direction: WorktreeSelection.Direction) -> KeyPress.Result {
        let previous = selection
        let current = worktrees.firstIndex { $0.id == previous }
        selection = WorktreeSelection.move(from: current, direction: direction, disabled: disabled)
            .map { worktrees[$0].id }
        guard let worktree = worktrees.first(where: { $0.id == selection }) else { return .ignored }
        if selection != previous {
            AccessibilityNotification.Announcement(accessibilityLabel(for: worktree)).post()
        }
        return .handled
    }

    private func accessibilityLabel(for worktree: Worktree) -> String {
        let label = "\(worktree.displayTitle), \(worktree.path)"
        if let reason = worktree.unavailableReason {
            return "\(label), unavailable: \(reason)"
        }
        return label
    }
}
