import CafecitoCore
import CafecitoData
import SwiftUI

struct CaptureMenu: View {
    let activity: TabActivity

    var body: some View {
        Menu {
            CapturePicker(activity: activity)
                .pickerStyle(.inline)
        } label: {
            Label(title, systemImage: symbol)
                .labelStyle(.titleAndIcon)
        }
        .help("Capture mode of this tab")
        .accessibilityInputLabels(["Capture", title])
    }

    private var symbol: String {
        activity.captureState.isRecording ? "record.circle" : "eye.slash"
    }

    private var title: String {
        "Capture: \(activity.captureState.inEffect?.title ?? "None")"
    }
}
