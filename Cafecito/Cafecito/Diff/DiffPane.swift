import CafecitoCore
import SwiftUI

struct DiffPane: View {
    let state: DiffLoadState
    let retry: () -> Void

    var body: some View {
        switch state {
        case .none:
            ContentUnavailableView("Select a file to see its diff", systemImage: "doc.text")
        case .loading:
            ProgressView()
                .accessibilityLabel("Loading diff")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notShown(let message):
            ContentUnavailableView(message, systemImage: "info.circle")
        case .failed(let message):
            ContentUnavailableView {
                Label("Could not load diff", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Retry", action: retry)
            }
        case .loaded(let model):
            VStack(alignment: .leading, spacing: 8) {
                Text(model.title)
                    .font(.headline)
                    .textSelection(.enabled)
                HStack {
                    Text(model.kindLabel)
                    Text(model.sectionLabel)
                    Spacer()
                    Text("+\(model.addedCount) / -\(model.removedCount)")
                        .monospacedDigit()
                        .accessibilityLabel("\(model.addedCount) lines added, \(model.removedCount) lines removed")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let warning = model.warningNote {
                    Text(warning)
                        .foregroundStyle(.secondary)
                }
                Divider()
                switch model.body {
                case .rows(let rows):
                    ScrollView([.horizontal, .vertical]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(rows) { row in
                                DiffRowView(row: row)
                            }
                            if let note = model.hiddenNote {
                                Text(note)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                case .binary(let message), .empty(let message):
                    ContentUnavailableView(message, systemImage: "doc.text")
                }
            }
            .padding(8)
        }
    }
}

private struct DiffRowView: View {
    let row: DiffDisplayRow

    var body: some View {
        HStack(spacing: 8) {
            gutter(row.oldNumber)
            gutter(row.newNumber)
            Text(row.marker)
                .frame(width: 12)
            Text(row.text)
                .fixedSize(horizontal: true, vertical: false)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .font(.system(.body, design: .monospaced))
        .foregroundStyle(row.kind == .hunkHeader ? .secondary : .primary)
        .background(background)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
    }

    private func gutter(_ number: Int?) -> some View {
        Text(number.map(String.init) ?? "")
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(width: 56, alignment: .trailing)
    }

    private var background: Color {
        switch row.kind {
        case .added: .green.opacity(0.12)
        case .removed: .red.opacity(0.12)
        case .hunkHeader: .secondary.opacity(0.08)
        default: .clear
        }
    }
}
