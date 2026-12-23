import SwiftUI

struct ReporterSkillView: View {
    let result: Result<String, any Error>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reporter skill")
                .font(.headline)
            Text("This is the exact text of the skill file the Cafecito plugin ships. Cafecito records events through the plugin's hooks, not through this skill.")
                .foregroundStyle(.secondary)
            switch result {
            case let .success(text):
                ScrollView {
                    Text(verbatim: text)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .border(.separator)
            case let .failure(error):
                Label("The reporter skill cannot be shown: \(error.localizedDescription)", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
                Spacer()
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(minWidth: 420, idealWidth: 520, minHeight: 320, idealHeight: 420)
    }
}
