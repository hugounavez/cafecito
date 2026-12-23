import CafecitoCore
import SwiftUI

struct FeedRowView: View {
    let row: ActivityFeed.Row
    let showTerminal: () -> Void
    @ScaledMetric private var symbolWidth = 18.0
    @ScaledMetric private var laneIndent = 14.0
    @ScaledMetric private var ruleWidth = 2.0

    var body: some View {
        let text = FeedRowText(row)
        HStack(spacing: 0) {
            ForEach(0 ..< text.visibleDepth, id: \.self) { _ in
                Rectangle()
                    .fill(.tertiary)
                    .frame(width: ruleWidth)
                    .padding(.trailing, laneIndent - ruleWidth)
                    .accessibilityHidden(true)
            }
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: symbol)
                    .foregroundStyle(color)
                    .frame(width: symbolWidth)
                    .accessibilityHidden(true)
                VStack(alignment: .leading) {
                    if let caption = text.laneCaption {
                        Text(caption)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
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
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel(text))
        .accessibilityAction(named: "Go to Terminal") {
            if row.content.isFailedToolCall {
                showTerminal()
            }
        }
    }

    private func accessibilityLabel(_ text: FeedRowText) -> String {
        guard let date else { return text.accessibilityLabel }
        return "\(text.accessibilityLabel), \(date.formatted(date: .omitted, time: .standard))"
    }

    private var color: Color {
        switch row.content {
        case let .toolCall(call):
            switch call.outcome {
            case .running: .blue
            case .succeeded: .green
            case .failed: .red
            case .interrupted: .orange
            case .noResult: .secondary
            }
        case let .delegation(delegation):
            switch delegation.status {
            case .running: .blue
            case .finished: .green
            case .failed: .red
            case .interrupted: .orange
            case .noResult: .secondary
            }
        case .event, .quiet: .secondary
        }
    }

    private var date: Date? {
        switch row.content {
        case let .event(event): event.timestamp
        case let .toolCall(call): call.firstSeenAt
        case let .delegation(delegation): delegation.call.firstSeenAt
        case .quiet: nil
        }
    }

    private var symbol: String {
        switch row.content {
        case let .event(event): symbol(for: event.kind)
        case let .toolCall(call): symbol(for: call.outcome)
        case let .delegation(delegation): symbol(for: delegation.status)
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
        case .subagentStarted, .subagentStopped: "person.2"
        case .toolFailed, .toolFinished, .toolStarted: "wrench.and.screwdriver"
        case .turnFinished: "flag.checkered"
        case .unknown: "questionmark.circle"
        }
    }

    private func symbol(for status: Delegation.Status) -> String {
        switch status {
        case .running: "play.circle.fill"
        case .finished: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .interrupted: "pause.circle.fill"
        case .noResult: "questionmark.circle"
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
