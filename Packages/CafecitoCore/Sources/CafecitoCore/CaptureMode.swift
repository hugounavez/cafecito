public enum CaptureMode: String, CaseIterable, Sendable {
    case full
    case metadataOnly = "metadata"
    case off
}

public extension CaptureMode {
    var title: String {
        switch self {
        case .full: "Full"
        case .metadataOnly: "Metadata only"
        case .off: "Off"
        }
    }
}
