import CafecitoCore
import SwiftUI

struct EventFieldView: View {
    let field: EventInspection.Field

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(field.name.label)
                .font(.caption.bold())
                .accessibilityAddTraits(.isHeader)
            switch field.value {
            case let .recorded(text, mayBeCut):
                Text(verbatim: text)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                if mayBeCut {
                    InspectorNote(text: "Long text is cut off when recorded")
                }
            case .notCaptured:
                InspectorNote(text: "Not captured (metadata only)")
            case .unknownCapture:
                InspectorNote(text: "Not recorded, and the capture mode of this event is unknown")
            case .noneRecorded:
                InspectorNote(text: "None recorded")
            case .notPartOfEvent:
                EmptyView()
            case .notReported:
                InspectorNote(text: "Not available, Claude Code hooks do not report it")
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
