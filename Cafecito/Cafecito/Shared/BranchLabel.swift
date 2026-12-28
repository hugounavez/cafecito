import CafecitoCore
import SwiftUI

struct BranchLabel: View {
    let head: GitHead

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            Text(head.label)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help(head.summary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(head.summary)
    }

    private var symbol: String {
        switch head {
        case .branch: "arrow.triangle.branch"
        case .detached: "smallcircle.filled.circle"
        case .unreadable: "exclamationmark.triangle"
        }
    }
}
