import CafecitoCore
import SwiftUI

struct TimelineLegendView: View {
    let kinds: [TimelineKind]

    var body: some View {
        if !kinds.isEmpty {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)]) {
                ForEach(kinds, id: \.self) { kind in
                    Label {
                        Text(kind.label)
                    } icon: {
                        Image(systemName: kind.symbolName)
                            .foregroundStyle(kind.colorToken.color)
                    }
                }
            }
            .font(.caption)
        }
    }
}
