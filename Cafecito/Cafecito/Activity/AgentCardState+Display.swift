import CafecitoCore
import SwiftUI

extension AgentCard.State {
    var label: String {
        switch self {
        case .waiting: "Waiting for you"
        case .failed: "Failed"
        case .working: "Working"
        case .done: "Done"
        case .idle: "Idle"
        case .noSession: "No session"
        }
    }

    var symbol: String {
        switch self {
        case .waiting: "hand.raised.fill"
        case .failed: "xmark.circle.fill"
        case .working: "play.circle.fill"
        case .done: "checkmark.circle.fill"
        case .idle: "pause.circle"
        case .noSession: "circle.dotted"
        }
    }

    var tint: Color {
        switch self {
        case .waiting: .orange
        case .failed: .red
        case .working: .blue
        case .done: .green
        case .idle, .noSession: .secondary
        }
    }
}
