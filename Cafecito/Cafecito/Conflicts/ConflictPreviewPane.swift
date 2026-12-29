import CafecitoCore
import SwiftUI

struct ConflictPreviewPane: View {
    let state: ConflictPreviewState
    let retry: () -> Void
    var body: some View {
        switch state {
        case .none:
            ContentUnavailableView("Select a file to see its conflict", systemImage: "exclamationmark.triangle")
        case .loading:
            ProgressView()
                .accessibilityLabel("Loading conflict")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notConflicted(let path):
            ContentUnavailableView(
                "\(path) is no longer conflicted",
                systemImage: "checkmark.circle",
                description: Text("It was resolved while this screen was open. The list has been refreshed."),
            )
        case .failed(let message):
            ContentUnavailableView {
                Label("Could not load conflict", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Retry", action: retry)
            }
        case .loaded(let model):
            LoadedConflictView(model: model)
                .id(model.path)
        }
    }

}

private struct LoadedConflictView: View {
    let model: ConflictPreviewModel
    @State private var selectedPane: ConflictPreviewModel.PaneID = .ours

    var body: some View {
        let pane = model.pane(selectedPane) ?? model.pane(model.defaultPane)
        return VStack(alignment: .leading, spacing: 8) {
            Text(model.path)
                .font(.headline)
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            Text(model.kindTitle)
                .font(.subheadline)
            Text(model.operationTitle)
                .font(.subheadline)
            if let detail = model.operationDetail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let modeNote = model.modeNote {
                Text(modeNote)
                    .font(.caption)
            }
            Text(ConflictPreviewModel.readOnlyHint)
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Version", selection: $selectedPane) {
                ForEach(model.panes) { pane in
                    Text(pane.title).tag(pane.id)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Conflict version")
            if let pane {
                ForEach(pane.notes, id: \.self) { note in
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider()
                switch pane.body {
                case .lines(let lines):
                    ScrollView([.horizontal, .vertical]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(lines) { line in
                                ConflictLineView(line: line)
                            }
                            if let note = pane.hiddenNote {
                                Text(note)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityLabel(pane.accessibilityLabel)
                case .message(let message):
                    ContentUnavailableView(message, systemImage: "doc.text")
                        .accessibilityLabel(pane.accessibilityLabel)
                }
            }
        }
        .padding(8)
    }
}

private struct ConflictLineView: View {
    let line: ConflictPreviewModel.Line

    var body: some View {
        HStack(spacing: 8) {
            Text(String(line.number))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
            Text(line.marker)
                .bold()
                .frame(width: 12)
            Text(line.text)
                .fixedSize(horizontal: true, vertical: false)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .font(.system(.body, design: .monospaced))
        .background(line.isChanged ? Color.green.opacity(0.12) : .clear)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(line.accessibilityLabel)
    }
}
