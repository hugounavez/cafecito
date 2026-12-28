import CafecitoCore
import SwiftUI

struct EventInspectorHeader: View {
    let inspection: EventInspection
    let close: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading) {
                Text(verbatim: inspection.title)
                    .font(.headline)
                if let subtitle = inspection.subtitle {
                    Text(verbatim: subtitle)
                        .foregroundStyle(.secondary)
                }
                Text(inspection.date, format: .dateTime.month().day().hour().minute().second())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .textSelection(.enabled)
            Spacer()
            Button("Close Details", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Close details")
        }
    }
}
