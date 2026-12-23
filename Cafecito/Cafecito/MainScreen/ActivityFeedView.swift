import CafecitoCore
import CafecitoData
import SwiftUI

struct ActivityFeedView: View {
    let activity: TabActivity
    let isWrapped: Bool
    let isFocused: FocusState<Bool>.Binding
    let showTerminal: () -> Void
    @State private var selection: ActivityFeed.Row.ID?

    var body: some View {
        VStack(spacing: 0) {
            if let failure = activity.failure {
                problem(failure)
            }
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 0) {
                    ForEach(activity.health(at: context.date).visibleReasons) { reason in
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

    private var feedAndInspector: some View {
        VSplitView {
            VStack(spacing: 0) {
                ActivityFeedList(rows: activity.feed.rows, selection: $selection, isFocused: isFocused, showTerminal: showTerminal)
                ActivityFeedFooter(activity: activity)
            }
            .frame(minHeight: 120, maxHeight: .infinity)
            if let inspection {
                VStack(spacing: 0) {
                    EventInspector(inspection: inspection) { selection = nil }
                        .id(selection)
                }
                .frame(minHeight: 120, idealHeight: 240, maxHeight: .infinity)
            }
        }
        .onKeyPress(.escape) {
            guard inspection != nil else { return .ignored }
            selection = nil
            return .handled
        }
    }

    private var inspection: EventInspection? {
        selection.flatMap { activity.feed.row(id: $0) }.flatMap { EventInspection($0.content) }
    }

    @ViewBuilder private var emptyState: some View {
        if activity.captureState.isRecording {
            ContentUnavailableView {
                Label("No activity yet", systemImage: "list.bullet.rectangle")
            } description: {
                Text(EmptyFeedHint.detail(isWrapped: isWrapped))
            }
        } else {
            ContentUnavailableView("Capture is off", systemImage: "eye.slash")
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
