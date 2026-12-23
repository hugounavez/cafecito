import CafecitoCore
import SwiftUI

struct NewWorktreeSheet: View {
    @Bindable var store: WorktreeActionsStore
    let folder: URL
    let repositoryPath: String
    let onClose: () -> Void
    @State private var isDestinationEdited = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Worktree")
                .font(.headline)
            Picker("Branch mode", selection: Binding(
                get: { store.addInput.mode },
                set: { mode in
                    store.addInput.mode = mode
                    store.addInput.branchName = ""
                    store.addInput.startPoint = ""
                },
            )) {
                Text("New branch").tag(WorktreeAddInput.Mode.newBranch)
                Text("Existing branch").tag(WorktreeAddInput.Mode.existingBranch)
                Text("Detached at…").tag(WorktreeAddInput.Mode.detached)
            }
            .pickerStyle(.segmented)
            switch store.addInput.mode {
            case .newBranch:
                TextField("Branch name", text: $store.addInput.branchName)
                TextField("Start point", text: $store.addInput.startPoint, prompt: Text("HEAD of the current worktree"))
            case .existingBranch:
                if store.branches.isEmpty, !store.isCheckingAdd, store.addPlan != nil {
                    Text("Every branch is already checked out in a worktree")
                } else {
                    Picker("Branch", selection: $store.addInput.branchName) {
                        Text("Choose a branch").tag("")
                        ForEach(store.branches, id: \.self) { branch in
                            Text(branch).tag(branch)
                        }
                    }
                }
            case .detached:
                TextField("Commit-ish", text: $store.addInput.startPoint)
            }
            HStack {
                TextField("Folder", text: Binding(
                    get: { store.addInput.destination },
                    set: {
                        isDestinationEdited = true
                        store.addInput.destination = $0
                    },
                ))
                Button("Choose…", action: chooseParent)
            }
            if let plan = store.addPlan {
                ForEach(Array(plan.problems.enumerated()), id: \.offset) { _, problem in
                    Label(problem.message, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
                Text(plan.preview)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }
            if let failure = store.addFailure {
                Text(failure.message)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
            HStack {
                if store.isRunning || store.isCheckingAdd {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(store.isCheckingAdd ? "Checking worktree" : "Creating worktree")
                }
                Spacer()
                Button("Cancel", role: .cancel, action: onClose)
                    .keyboardShortcut(.cancelAction)
                Button("Create") {
                    Task {
                        if await store.create(folder: folder) != nil { onClose() }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(store.addPlan?.isReady != true || store.addPlan?.input != store.addInput)
            }
        }
        .disabled(store.isRunning)
        .interactiveDismissDisabled(store.isRunning)
        .padding(20)
        .frame(width: 540)
        .onAppear { store.refreshAddPlan(folder: folder) }
        .onChange(of: store.addInput) { old, input in
            if !isDestinationEdited, old.mode != input.mode || old.branchName != input.branchName || old.startPoint != input.startPoint {
                store.addInput.destination = WorktreeAddPlan.suggestedDestination(
                    repositoryPath: repositoryPath,
                    branch: input.mode == .detached ? input.startPoint : input.branchName,
                )
            }
            store.refreshAddPlan(folder: folder)
        }
        .onDisappear { store.cancelAdd() }
    }

    private func chooseParent() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let parent = panel.url else { return }
        isDestinationEdited = true
        let destination = store.addInput.destination.isEmpty
            ? WorktreeAddPlan.suggestedDestination(repositoryPath: repositoryPath, branch: store.addInput.branchName)
            : store.addInput.destination
        let name = URL(filePath: destination).lastPathComponent
        store.addInput.destination = parent.appending(path: name).path
    }
}
