public enum CaptureState: Sendable, Equatable {
    case applied(CaptureMode)
    case failed(requested: CaptureMode, inEffect: CaptureMode?, reason: String)
}

public extension CaptureState {
    var inEffect: CaptureMode? {
        switch self {
        case let .applied(mode): mode
        case let .failed(_, inEffect, _): inEffect
        }
    }

    var isRecording: Bool {
        inEffect != nil && inEffect != .off
    }

    var failureMessage: String? {
        guard case let .failed(requested, inEffect, reason) = self else { return nil }
        let outcome = switch inEffect {
        case .full: "This tab is still capturing in full."
        case .metadataOnly: "This tab is still capturing metadata."
        case .off: "Capture is off for this tab."
        case nil: "Nothing is being recorded for this tab."
        }
        return "Could not set capture to \(requested.title.lowercased()). \(outcome) \(reason)"
    }
}
