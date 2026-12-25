import CafecitoCore
import CafecitoData
import SwiftUI

struct QuickLookPanel: View {
    let session: TerminalSession
    let close: () -> Void

    private var isTicking: Bool {
        session.activity.card.state == .working || session.activity.card.state == .waiting
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: isTicking ? 1 : 60)) { context in
            let summary = QuickLookSummary(
                tabName: session.title,
                folder: session.currentDirectory.map { ($0.path as NSString).abbreviatingWithTildeInPath },
                card: session.activity.card,
                rows: session.activity.feed.rows,
                now: context.date,
            )
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(summary.tabName)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Label(summary.state.label, systemImage: summary.state.symbol)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(summary.state.tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(summary.state.tint.opacity(0.15), in: Capsule())
                    Button(action: close) {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .accessibilityLabel("Close Quick Look")
                }
                if let folder = summary.folder {
                    Text(folder)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if let action = summary.currentAction {
                    Text(action)
                        .font(.system(.callout, design: .monospaced))
                        .lineLimit(2)
                }
                HStack {
                    if let elapsed = summary.elapsedText {
                        Text("Elapsed \(elapsed)")
                    }
                    Text("^[\(summary.changedFileCount) changed file](inflect: true)")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                Divider()
                if let emptyMessage = summary.emptyMessage {
                    Text(emptyMessage)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(summary.lines) { line in
                        lineView(line)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(summary.accessibilityLabel)
        }
        .padding(12)
        .frame(width: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(radius: 8)
    }

    private func lineView(_ line: QuickLookSummary.Line) -> some View {
        HStack(alignment: .firstTextBaseline) {
            if line.isFailure {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title)
                    .foregroundStyle(line.isFailure ? Color.red : .primary)
                if let detail = line.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            if let date = line.timestamp {
                Text(date, format: .dateTime.hour().minute().second())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            line.timestamp.map { "\(line.accessibilityLabel), at \($0.formatted(date: .omitted, time: .standard))" }
                ?? line.accessibilityLabel,
        )
    }
}
