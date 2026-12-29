import CafecitoCore
import CafecitoData
import SwiftUI

struct ActivityFeedView: View {
    let activity: TabActivity
    let isWrapped: Bool
    let isFocused: FocusState<Bool>.Binding
    let folder: URL?
    let openDiff: (GitPath) -> Void
    let showTerminal: () -> Void
    @State private var selection: ActivityFeed.Row.ID?
    @State private var confirmsClear = false
    @State private var clearFailure: String?
    @State private var discovered: (folder: URL?, repository: FileLinkContext.Repository)?

    var body: some View {
        VStack(spacing: 0) {
            header
            if let failure = activity.failure {
                problem(failure)
            }
            if let clearFailure {
                problem(clearFailure)
            }
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 0) {
                    ForEach(activity.health(at: context.date).reasons) { reason in
                        problem(reason.message)
                    }
                }
            }
            if activity.feed.rows.isEmpty {
                emptyState
                    .frame(maxHeight: .infinity)
                    .focusable()
                    .focused(isFocused)
            } else {
                feedAndInspector
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Activity", systemImage: "waveform.path")
                    .font(.headline)
                Spacer()
                Button("Clear", systemImage: "trash") { confirmsClear = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Clear Activity for this tab")
                    .disabled(activity.feed.rows.isEmpty)
            }
            if let last = activity.lastEventAt {
                Text("Last event \(last.formatted(date: .omitted, time: .standard))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .confirmationDialog("Clear Activity for this tab?", isPresented: $confirmsClear) {
            Button("Clear Activity", role: .destructive, action: clear)
        } message: {
            Text("This deletes the recorded events from disk. It can't be undone.")
        }
    }

    private func clear() {
        do {
            try activity.clear()
            clearFailure = nil
            selection = nil
        } catch {
            clearFailure = "Could not clear Activity: \(error.localizedDescription)"
        }
    }

    private var feedAndInspector: some View {
        VSplitView {
            VStack(spacing: 0) {
                ActivityFeedList(rows: activity.feed.rows, selection: $selection, isFocused: isFocused, showTerminal: showTerminal)
                ActivityFeedFooter(activity: activity)
            }
            .frame(minHeight: 120, maxHeight: .infinity)
            if let inspection {
                VStack(spacing: 0) {
                    EventInspector(inspection: inspection, fileLinks: fileLinks) { selection = nil }
                        .id(selection)
                }
                .frame(minHeight: 120, idealHeight: 240, maxHeight: .infinity)
            }
        }
        .task(id: folder) {
            guard let folder else {
                discovered = (nil, .none)
                return
            }
            let top = await RepositoryLocator(git: GitService(runner: ProcessGitRunner())).top(of: folder)
            guard !Task.isCancelled else { return }
            discovered = (folder, top.map { .found($0.path) } ?? .none)
        }
        .onKeyPress(.escape) {
            guard inspection != nil else { return .ignored }
            selection = nil
            return .handled
        }
    }

    private var fileLinks: FileLinkContext {
        FileLinkContext(
            resolver: .local(),
            tabDirectory: folder?.path,
            repository: discovered.flatMap { $0.folder == folder ? $0.repository : nil } ?? .loading,
            openDiff: openDiff,
        )
    }

    private var inspection: EventInspection? {
        selection.flatMap { activity.feed.row(id: $0) }.flatMap { EventInspection($0.content) }
    }

    @ViewBuilder private var emptyState: some View {
        ContentUnavailableView {
            Label("No activity yet", systemImage: "list.bullet.rectangle")
        } description: {
            Text(EmptyFeedHint.detail(isWrapped: isWrapped))
        }
    }

    private func problem(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
    }
}
