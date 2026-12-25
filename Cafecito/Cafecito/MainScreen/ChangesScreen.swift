import CafecitoCore
import SwiftUI

struct ChangesScreen: View {
    @Bindable var store: ChangesStore
    let folder: URL?
    @State private var diff = DiffStore()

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
                if store.isWriting {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Updating changes")
                }
                Button("Refresh", systemImage: "arrow.clockwise") {
                    store.load(folder: folder)
                }
                .disabled(folder == nil || store.isLoading || store.isWriting)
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
                    }
                    Button("Dismiss") { store.dismissWriteFailure() }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Write failed")
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
            diff.load(row: row, folder: folder)
        }
        .onChange(of: store.writeFailure) { _, failure in
            if let failure {
                AccessibilityNotification.Announcement(failure.summary).post()
            }
        }
        .onDisappear {
            store.stop()
            diff.stop()
        }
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
                ContentUnavailableView("No changes", systemImage: "checkmark.circle")
            } else {
                HSplitView {
                    List(selection: $store.selection) {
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
                                            .disabled(store.isWriting || store.isLoading)
                                        }
                                    }
                                    .contextMenu {
                                        if let action = GitWriteControls.rowAction(for: row.section) {
                                            Button(GitWriteControls.rowLabel(action, row: row)) {
                                                store.perform(GitWriteRequest(action: action, rows: [row]), folder: folder)
                                            }
                                            .disabled(store.isWriting || store.isLoading)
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
                                            isBusy: store.isWriting || store.isLoading,
                                            hasConflicts: hasConflicts,
                                        ))
                                        .help(GitWriteControls.headerHelp(action, hasConflicts: hasConflicts))
                                    }
                                }
                            }
                        }
                    }
                    .frame(minWidth: 260)
                    DiffPane(state: diff.state(for: store.selection, folder: folder)) {
                        store.load(folder: folder)
                    }
                        .frame(minWidth: 200)
                }
            }
        }
    }
}
