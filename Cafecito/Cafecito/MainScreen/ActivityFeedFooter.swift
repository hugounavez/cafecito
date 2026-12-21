import CafecitoCore
import CafecitoData
import SwiftUI

struct ActivityFeedFooter: View {
    let activity: TabActivity

    var body: some View {
        if activity.captureState.isRecording {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let quiet = activity.feed.ongoingQuiet(at: context.date) {
                    label(Text(FeedRowText.quiet(quiet)), systemImage: "moon.zzz")
                }
            }
        } else {
            label(Text("Capture is off"), systemImage: "eye.slash")
        }
    }

    private func label(_ title: Text, systemImage: String) -> some View {
        Label {
            title
        } icon: {
            Image(systemName: systemImage)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
    }
}
