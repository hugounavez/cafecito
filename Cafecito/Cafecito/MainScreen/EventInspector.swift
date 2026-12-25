import CafecitoCore
import SwiftUI

struct EventInspector: View {
    let inspection: EventInspection
    let fileLinks: FileLinkContext
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                EventInspectorHeader(inspection: inspection, close: close)
                ForEach(inspection.fields.filter { $0.value != .notPartOfEvent }) { field in
                    EventFieldView(field: field, paths: inspection.filePaths, fileLinks: fileLinks)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Event details")
    }
}
