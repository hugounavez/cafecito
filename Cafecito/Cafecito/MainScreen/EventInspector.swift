import CafecitoCore
import SwiftUI

struct EventInspector: View {
    let inspection: EventInspection
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                EventInspectorHeader(inspection: inspection, close: close)
                ForEach(inspection.fields.filter { $0.value != .notPartOfEvent }) { field in
                    EventFieldView(field: field)
                }
                if !missingNames.isEmpty {
                    InspectorNote(text: "Not part of this event: \(missingNames)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Event details")
    }

    private var missingNames: String {
        inspection.fields
            .filter { $0.value == .notPartOfEvent }
            .map { String(localized: $0.name.label) }
            .formatted(.list(type: .and))
    }
}
