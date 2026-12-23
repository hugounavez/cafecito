import SwiftUI

struct CaptureReportView: View {
    let result: Result<String, any Error>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What Cafecito captures")
                .font(.headline)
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
                Label("The capture details cannot be shown: \(error.localizedDescription)", systemImage: "exclamationmark.triangle.fill")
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
        .frame(minWidth: 520, idealWidth: 640, minHeight: 400, idealHeight: 560)
    }
}
