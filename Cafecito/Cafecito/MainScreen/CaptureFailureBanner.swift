import SwiftUI

struct CaptureFailureBanner: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityLabel("Warning")
            Text(message)
                .textSelection(.enabled)
            Spacer()
            Button("Retry", action: retry)
        }
        .padding(8)
    }
}
