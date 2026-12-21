import CafecitoCore
import SwiftUI

struct StatusIcon: View {
    let capture: CaptureState
    let failure: String?
    let status: AgentStatus
    let warning: String?

    var body: some View {
        Image(systemName: problem == nil ? symbol : "exclamationmark.triangle.fill")
            .foregroundStyle(problem == nil ? color : .orange)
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
        guard capture.isRecording else { return .secondary }
        return switch status {
        case .noSession, .unknown, .idle: .secondary
        case .running: .blue
        case .failed: .red
        case .ended: .green
        }
    }

    private var label: String {
        guard capture.isRecording else { return "Capture off" }
        return switch status {
        case .unknown: "Waiting for activity"
        case .noSession: "No session"
        case .idle: "Idle"
        case .running: "Running"
        case .failed: "Failed"
        case .ended: "Ended"
        }
    }

    private var problem: String? {
        capture.failureMessage ?? failure
    }

    private var summary: String {
        problem ?? [label, warning].compactMap(\.self).joined(separator: ". ")
    }

    private var symbol: String {
        guard capture.isRecording else { return "eye.slash" }
        return switch status {
        case .unknown: "questionmark.circle"
        case .noSession: "circle.dotted"
        case .idle: "pause.circle"
        case .running: "play.circle.fill"
        case .failed: "xmark.circle.fill"
        case .ended: "checkmark.circle.fill"
        }
    }
}
