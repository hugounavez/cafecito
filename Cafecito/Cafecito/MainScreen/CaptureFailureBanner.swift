import SwiftUI

struct CaptureFailureBanner: View {
    let message: String
    var actionTitle: LocalizedStringResource = "Retry"
    let retry: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityLabel("Warning")
            Text(message)
                .textSelection(.enabled)
            Spacer()
            Button(action: retry) {
                Text(actionTitle)
            }
        }
        .padding(8)
    }
}
