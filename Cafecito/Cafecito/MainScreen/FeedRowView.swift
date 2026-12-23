import CafecitoCore
import SwiftUI

struct FeedRowView: View {
    let row: ActivityFeed.Row
    let showTerminal: () -> Void
    @ScaledMetric private var symbolWidth = 18.0

    var body: some View {
        let text = FeedRowText(row.content)
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(text.title)
                if let subtitle = text.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if row.content.isFailedToolCall {
                Button("Go to Terminal", systemImage: "terminal", action: showTerminal)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Go to the terminal of this tab")
            }
            if let date {
                Text(date, format: .dateTime.hour().minute().second())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        guard case let .toolCall(call) = row.content else { return .secondary }
        return switch call.outcome {
        case .running: .blue
        case .succeeded: .green
        case .failed: .red
        case .interrupted: .orange
        case .noResult: .secondary
        }
    }

    private var date: Date? {
        switch row.content {
        case let .event(event): event.timestamp
        case let .toolCall(call): call.firstSeenAt
        case .quiet: nil
        }
    }

    private var symbol: String {
        switch row.content {
        case let .event(event): symbol(for: event.kind)
        case let .toolCall(call): symbol(for: call.outcome)
        case .quiet: "moon.zzz"
        }
    }

    private func symbol(for kind: ActivityEvent.Kind) -> String {
        switch kind {
        case .compactionStarted: "arrow.down.right.and.arrow.up.left"
        case .notification: "bell"
        case .permissionRequested: "hand.raised"
        case .promptSubmitted: "text.bubble"
        case .sessionEnded: "stop.circle"
        case .sessionStarted: "play.circle"
        case .toolFailed, .toolFinished, .toolStarted: "wrench.and.screwdriver"
        case .turnFinished: "flag.checkered"
        case .unknown: "questionmark.circle"
        }
    }

    private func symbol(for outcome: ToolCall.Outcome) -> String {
        switch outcome {
        case .running: "play.circle.fill"
        case .succeeded: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .interrupted: "pause.circle.fill"
        case .noResult: "questionmark.circle"
        }
    }
}
