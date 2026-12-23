import CafecitoCore
import SwiftUI

extension TimelineColorToken {
    var color: Color {
        switch self {
        case .gray: .gray
        case .blue: .blue
        case .purple: .purple
        case .teal: .teal
        case .orange: .orange
        case .green: .green
        case .red: .red
        }
    }
}
