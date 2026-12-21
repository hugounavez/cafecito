import CafecitoCore
import CafecitoData
import SwiftUI

struct CaptureSettingsView: View {
    @Bindable var settings: CaptureSettings

    var body: some View {
        Form {
            Section {
                Picker("Default capture", selection: $settings.defaultMode) {
                    ForEach(CaptureMode.allCases, id: \.self) { mode in
                        Text(mode.title)
                            .tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
            } footer: {
                Text("\(explanation) Changes apply to open tabs from the next event. What was already captured stays on this Mac.")
                    .foregroundStyle(.secondary)
            }
            if settings.overridingTabCount > 0 {
                Text("Open tabs with their own setting, which keep it: \(settings.overridingTabCount)")
            }
            ForEach(settings.failures) { failure in
                Label(failure.message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var explanation: String {
        switch settings.defaultMode {
        case .full: "Records events plus the text of prompts, commands, file paths and errors."
        case .metadataOnly: "Records events, tool names and timings, without prompt, command, path or error text."
        case .off: "Records nothing, and tab status does not update."
        }
    }
}
