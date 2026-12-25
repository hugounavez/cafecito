import CafecitoCore
import SwiftUI

struct EventFieldView: View {
    let field: EventInspection.Field
    let paths: [EventInspection.FilePath]
    let fileLinks: FileLinkContext

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(field.name.label)
                .font(.caption.bold())
                .accessibilityAddTraits(.isHeader)
            switch field.value {
            case let .recorded(text, mayBeCut):
                if field.name == .paths, !paths.isEmpty {
                    ForEach(paths) { path in
                        FilePathRow(path: path, fileLinks: fileLinks)
                    }
                } else {
                    Text(verbatim: text)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                }
                if mayBeCut {
                    InspectorNote(text: "Long text is cut off when recorded")
                }
            case .notPartOfEvent:
                EmptyView()
            case .notReported:
                InspectorNote(text: "Not reported by Claude Code for this call")
            }
        }
    }
}

extension EventInspection.Field.Name {
    var label: LocalizedStringResource {
        switch self {
        case .command: "Command"
        case .paths: "Paths"
        case .exitStatus: "Exit status"
        case .error: "Error"
        case .prompt: "Prompt"
        case .result: "Result"
        }
    }
}
