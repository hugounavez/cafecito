import CafecitoCore
import SwiftUI

struct StatusIcon: View {
    let failure: String?
    let status: AgentStatus
    let warning: String?

    var body: some View {
        Image(systemName: failure == nil ? symbol : "exclamationmark.triangle.fill")
            .foregroundStyle(failure == nil ? color : .orange)
            .overlay(alignment: .bottomTrailing) {
                if warning != nil {
                    Circle()
                        .fill(.orange)
                        .frame(width: 6, height: 6)
                }
            }
            .help(summary)
            .accessibilityLabel(summary)
    }

    private var color: Color {
        switch status {
        case .noSession, .unknown, .idle: .secondary
        case .running: .blue
        case .failed: .red
        case .ended: .green
        }
    }

    private var label: String {
        switch status {
        case .unknown: "Waiting for activity"
        case .noSession: "No session"
        case .idle: "Idle"
        case .running: "Running"
        case .failed: "Failed"
        case .ended: "Ended"
        }
    }

    private var summary: String {
        failure ?? [label, warning].compactMap(\.self).joined(separator: ". ")
    }

    private var symbol: String {
        switch status {
        case .unknown: "questionmark.circle"
        case .noSession: "circle.dotted"
        case .idle: "pause.circle"
        case .running: "play.circle.fill"
        case .failed: "xmark.circle.fill"
        case .ended: "checkmark.circle.fill"
        }
    }
}
