import CafecitoCore
import SwiftUI

struct ChangesScreen: View {
    @Bindable var store: ChangesStore
    let folder: URL?
    @State private var diff = DiffStore()
    @State private var conflict = ConflictPreviewStore()
    @State private var pendingDiscard: DiscardPlan?
    @State private var checkpoints: CheckpointsStore
    @State private var showsCheckpoints = false
    @State private var showsNewCheckpoint = false

    init(store: ChangesStore, folder: URL?) {
        self.store = store
        self.folder = folder
        _checkpoints = State(initialValue: CheckpointsStore(queue: store.writeQueue))
    }

    private struct DiffTaskID: Equatable {
        let selection: ChangeRowID?
        let revision: Int
        let folder: URL?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading) {
                    Text(folder?.lastPathComponent ?? "Changes")
                        .font(.headline)
                    if case .loaded(let model) = visibleState {
                        Text(model.summary)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if store.isLoading, visibleState.isLoaded {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Refreshing changes")
                }
                if checkpoints.isRollingBack {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Rolling back")
                }
                if store.isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(store.isPreparingDiscard ? "Preparing discard" : "Updating changes")
                }
                Button("Checkpoints", systemImage: "flag") {
                    checkpoints.load(folder: folder)
                    showsCheckpoints = true
                }
                .disabled(folder == nil)
                .help("Save and list checkpoints of the committed state")
                .popover(isPresented: $showsCheckpoints, arrowEdge: .bottom) {
                    CheckpointsPanel(
                        store: checkpoints, folder: folder, uncommittedCount: uncommittedCount,
                        isBusy: store.isBusy || store.isLoading,
                        onNew: {
                            showsCheckpoints = false
                            showsNewCheckpoint = true
                        },
                        onRollBack: { checkpoint in
                            showsCheckpoints = false
                            Task { await checkpoints.beginRollback(checkpoint, folder: folder) }
                        },
                    )
                }
                Button("Refresh", systemImage: "arrow.clockwise") {
                    store.load(folder: folder)
                }
                .disabled(folder == nil || store.isLoading || store.isBusy)
            }
            if let failure = store.writeFailure {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                    Text(failure.summary)
                        .textSelection(.enabled)
                    Spacer()
                    if store.canRetryWrite {
                        Button("Retry") { store.retryWrite() }
                            .disabled(store.isBusy)
                    }
                    Button("Dismiss") { store.dismissWriteFailure() }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Write failed")
            }
            if let report = checkpoints.rollbackReport {
                HStack(alignment: .top) {
                    Image(systemName: report.isFailure ? "exclamationmark.triangle" : "checkmark.circle")
                        .foregroundStyle(report.isFailure ? .orange : .green)
                        .accessibilityHidden(true)
                    Text(report.text)
                        .textSelection(.enabled)
                    Spacer()
                    Button("Dismiss") { checkpoints.dismissRollbackReport() }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(report.isFailure ? "Rollback failed" : "Rollback finished")
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog(
            pendingDiscard.map { DiscardConfirmation(plan: $0).title } ?? "",
            isPresented: Binding(
                get: { pendingDiscard != nil },
                set: { if !$0 { pendingDiscard = nil } },
            ),
            titleVisibility: .visible,
            presenting: pendingDiscard,
        ) { plan in
            Button(DiscardConfirmation(plan: plan).confirmTitle, role: .destructive) {
                store.discard(plan, folder: folder)
            }
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: { plan in
            Text(DiscardConfirmation(plan: plan).message)
        }
        .confirmationDialog(
            checkpoints.pendingRollback.map { RollbackConfirmation(plan: $0.plan).title } ?? "",
            isPresented: Binding(
                get: { checkpoints.pendingRollback != nil },
                set: { if !$0 { checkpoints.cancelRollback() } },
            ),
            titleVisibility: .visible,
            presenting: checkpoints.pendingRollback,
        ) { pending in
            Button(RollbackConfirmation(plan: pending.plan).confirmTitle, role: .destructive) {
                if let confirmed = checkpoints.takePendingRollback() {
                    Task {
                        await checkpoints.confirmRollback(confirmed)
                        if store.loadedFolder == confirmed.folder { store.load(folder: confirmed.folder) }
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.defaultAction)
        } message: { pending in
            Text(RollbackConfirmation(plan: pending.plan).message)
        }
        .sheet(isPresented: $showsNewCheckpoint) {
            NewCheckpointSheet(store: checkpoints, folder: folder, uncommittedCount: uncommittedCount) {
                showsNewCheckpoint = false
            }
        }
        .onChange(of: folder) { _, _ in
            pendingDiscard = nil
            showsCheckpoints = false
            showsNewCheckpoint = false
            checkpoints.stop()
            checkpoints.folderChanged()
        }
        .onChange(of: checkpoints.rollbackReport) { _, report in
            if let report {
                AccessibilityNotification.Announcement(report.text).post()
            }
        }
        .task(id: folder) {
            store.load(folder: folder)
        }
        .task(id: DiffTaskID(selection: store.selection, revision: store.revision, folder: folder)) {
            let row: ChangeRow?
            if case .loaded(let model) = visibleState, let selection = store.selection {
                row = model.row(for: selection)
            } else {
                row = nil
            }
            if row?.section == .conflicts {
                diff.load(row: nil, folder: folder)
                conflict.load(row: row, folder: folder)
            } else {
                conflict.load(row: nil, folder: folder)
                diff.load(row: row, folder: folder)
            }
        }
        .onChange(of: conflict.needsListRefresh) { _, needed in
            if needed, conflict.consumeListRefresh() {
                store.load(folder: folder)
            }
        }
        .onChange(of: store.requestOutcome) { _, outcome in
            if let message = outcome?.message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
        .onChange(of: store.writeFailure) { _, failure in
            if let failure {
                AccessibilityNotification.Announcement(failure.summary).post()
            }
        }
        .onDisappear {
            store.screenClosed()
            store.stop()
            diff.stop()
            conflict.stop()
            checkpoints.stop()
        }
    }

    private var uncommittedCount: Int? {
        if case .loaded(let model) = visibleState { model.totalCount } else { nil }
    }

    private var visibleState: ChangesLoadState {
        store.loadedFolder == folder ? store.state : .loading
    }

    @ViewBuilder
    private var content: some View {
        switch visibleState {
        case .noFolder:
            ContentUnavailableView("No folder", systemImage: "folder")
        case .loading:
            ProgressView()
                .accessibilityLabel("Loading changes")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notARepository:
            ContentUnavailableView(
                "Not a Git repository",
                systemImage: "folder.badge.questionmark",
                description: Text(visibleState.message ?? ""),
            )
        case .gitFailed(let message):
            ContentUnavailableView {
                Label("Could not load changes", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Retry") { store.load(folder: folder) }
            }
        case .loaded(let model):
            let hasConflicts = model.sections.contains { $0.section == .conflicts }
            if model.isEmpty {
                ContentUnavailableView {
                    Label("No changes", systemImage: "checkmark.circle")
                } description: {
                    if let outcome = store.requestOutcome {
                        RequestOutcomeText(outcome: outcome)
                    }
                }
            } else {
                HSplitView {
                    List(selection: Binding(get: { store.selection }, set: { store.userSelected($0) })) {
                        ForEach(model.sections, id: \.section) { section in
                            Section {
                                ForEach(section.rows) { row in
                                    HStack {
                                        HStack {
                                            Label(row.kind.label, systemImage: row.kind.symbolName)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            Text(row.displayPath)
                                        }
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel(row.accessibilityLabel)
                                        Spacer()
                                        if let action = GitWriteControls.rowAction(for: row.section) {
                                            Button {
                                                store.perform(GitWriteRequest(action: action, rows: [row]), folder: folder)
                                            } label: {
                                                Image(systemName: action == .stage ? "plus.circle" : "minus.circle")
                                            }
                                            .buttonStyle(.borderless)
                                            .accessibilityLabel(GitWriteControls.rowLabel(action, row: row))
                                            .help(GitWriteControls.rowHelp(action, row: row))
                                            .disabled(store.isBusy || store.isLoading)
                                        }
                                        if DiscardConfirmation.canOfferDiscard(section: row.section) {
                                            Button(role: .destructive) {
                                                prepareDiscard(DiscardPlan.make(rows: [row], in: model))
                                            } label: {
                                                Image(systemName: "trash")
                                            }
                                            .buttonStyle(.borderless)
                                            .accessibilityLabel(DiscardConfirmation.rowLabel(row))
                                            .help(DiscardConfirmation.rowHelp(row))
                                            .disabled(store.isBusy || store.isLoading)
                                        }
                                    }
                                    .contextMenu {
                                        if let action = GitWriteControls.rowAction(for: row.section) {
                                            Button(GitWriteControls.rowLabel(action, row: row)) {
                                                store.perform(GitWriteRequest(action: action, rows: [row]), folder: folder)
                                            }
                                            .disabled(store.isBusy || store.isLoading)
                                        }
                                        if DiscardConfirmation.canOfferDiscard(section: row.section) {
                                            Button("Discard…", role: .destructive) {
                                                prepareDiscard(DiscardPlan.make(rows: [row], in: model))
                                            }
                                            .disabled(store.isBusy || store.isLoading)
                                        }
                                    }
                                    .tag(row.id)
                                }
                                if section.hiddenCount > 0 {
                                    Text("\(section.hiddenCount) more not shown")
                                        .foregroundStyle(.secondary)
                                        .selectionDisabled()
                                }
                            } header: {
                                HStack {
                                    Text("\(section.section.title) (\(section.totalCount))")
                                        .accessibilityAddTraits(.isHeader)
                                    Spacer()
                                    if let action = GitWriteControls.headerAction(for: section.section, in: model) {
                                        Button(GitWriteControls.headerLabel(action)) {
                                            store.perform(.all(action), folder: folder)
                                        }
                                        .disabled(!GitWriteControls.isEnabled(
                                            rowCount: section.totalCount,
                                            isBusy: store.isBusy || store.isLoading,
                                            hasConflicts: hasConflicts,
                                        ))
                                        .help(GitWriteControls.headerHelp(action, hasConflicts: hasConflicts))
                                    }
                                    if DiscardConfirmation.canOfferDiscard(section: section.section) {
                                        Button(DiscardConfirmation.headerLabel(section.section), role: .destructive) {
                                            prepareDiscard(DiscardPlan.section(section.section, in: model))
                                        }
                                        .disabled(store.isBusy || store.isLoading || section.totalCount == 0)
                                    }
                                }
                            }
                        }
                    }
                    .frame(minWidth: 260)
                    detail(for: model)
                        .frame(minWidth: 200)
                }
            }
        }
    }

    @ViewBuilder
    private func detail(for model: ChangesModel) -> some View {
        if let selection = store.selection, selection.section == .conflicts {
            ConflictPreviewPane(state: conflict.state(for: selection, folder: folder)) {
                if let row = model.row(for: selection) {
                    conflict.load(row: row, folder: folder)
                }
            }
        } else if store.selection == nil, let outcome = store.requestOutcome {
            ContentUnavailableView {
                Label("No uncommitted changes", systemImage: "checkmark.circle")
            } description: {
                RequestOutcomeText(outcome: outcome)
            }
        } else {
            DiffPane(state: diff.state(for: store.selection, folder: folder)) {
                store.load(folder: folder)
            }
        }
    }

    private func prepareDiscard(_ result: Result<DiscardPlan, DiscardRefusal>) {
        switch result {
        case .success(let plan):
            Task {
                if let prepared = await store.prepareDiscard(plan, folder: folder) {
                    pendingDiscard = prepared
                }
            }
        case .failure(let refusal): store.reportDiscardRefusal(refusal)
        }
    }
}

private struct RequestOutcomeText: View {
    let outcome: ChangesSelectionRequest.Outcome

    var body: some View {
        VStack(spacing: 4) {
            if let message = outcome.message {
                Text(verbatim: message)
            }
            if let detail = outcome.detail {
                Text(verbatim: detail)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
