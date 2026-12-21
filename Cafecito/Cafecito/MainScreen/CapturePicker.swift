import CafecitoCore
import CafecitoData
import SwiftUI

struct CapturePicker: View {
    @Bindable var activity: TabActivity

    var body: some View {
        Picker("Capture", selection: $activity.captureModeOverride) {
            Text("Default (\(activity.defaultCaptureMode.title))")
                .tag(CaptureMode?.none)
            ForEach(CaptureMode.allCases, id: \.self) { mode in
                Text(mode.title)
                    .tag(CaptureMode?.some(mode))
            }
        }
    }
}
