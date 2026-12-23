import CafecitoCore
import CafecitoData
import SwiftUI

struct ActivityFeedView: View {
    let activity: TabActivity
    let isFocused: FocusState<Bool>.Binding

    var body: some View {
        VStack(spacing: 0) {
            if let failure = activity.failure {
                problem(failure)
            }
            if let warning = activity.skippedLinesWarning {
                problem(warning)
            }
            if activity.feed.rows.isEmpty {
                emptyState
                    .frame(maxHeight: .infinity)
                    .focusable()
                    .focused(isFocused)
            } else {
                ActivityFeedList(rows: activity.feed.rows, isFocused: isFocused)
                ActivityFeedFooter(activity: activity)
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        if activity.captureState.isRecording {
            ContentUnavailableView("No activity yet", systemImage: "list.bullet.rectangle")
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
