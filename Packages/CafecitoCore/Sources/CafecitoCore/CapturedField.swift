public struct CapturedField: Sendable, Equatable, Identifiable {
    public enum Availability: Sendable, Equatable {
        case always
        case fullCaptureOnly
        case neverRecorded

        public var label: String {
            switch self {
            case .always: "Full and Metadata only"
            case .fullCaptureOnly: "Full only"
            case .neverRecorded: "never recorded"
            }
        }
    }

    public let key: String
    public let summary: String
    public let availability: Availability

    public var id: String { key }

    public func isRecorded(in mode: CaptureMode) -> Bool {
        switch (mode, availability) {
        case (.off, _), (_, .neverRecorded): false
        case (.metadataOnly, .fullCaptureOnly): false
        case (.metadataOnly, .always), (.full, .always), (.full, .fullCaptureOnly): true
        }
    }
}

public extension CapturedField {
    static let all: [CapturedField] = [
        CapturedField(key: "timestamp", summary: "When the hook ran.", availability: .always),
        CapturedField(key: "kind", summary: "What happened, such as tool_started or turn_finished.", availability: .always),
        CapturedField(key: "session_id", summary: "The Claude Code session identifier.", availability: .always),
        CapturedField(key: "tool_name", summary: "The name of the tool, such as Bash or Edit.", availability: .always),
        CapturedField(key: "tool_use_id", summary: "The identifier that pairs a tool start with its result.", availability: .always),
        CapturedField(key: "agent_id", summary: "The sub-agent that ran the tool or that started or stopped, when there is one.", availability: .always),
        CapturedField(key: "agent_type", summary: "The type of the sub-agent, such as general-purpose.", availability: .always),
        CapturedField(
            key: "spawned_agent_id",
            summary: "The sub-agent that an Agent tool call started, as reported when the call returns.",
            availability: .always,
        ),
        CapturedField(key: "spawned_agent_type", summary: "The sub-agent type that an Agent tool call asked for.", availability: .always),
        CapturedField(key: "duration_ms", summary: "How long the tool ran, as reported by Claude Code.", availability: .always),
        CapturedField(key: "is_interrupt", summary: "Whether a failed tool was stopped by the user.", availability: .always),
        CapturedField(key: "notification_type", summary: "The kind of notification Claude Code showed.", availability: .always),
        CapturedField(key: "capture_mode", summary: "The capture mode of the tab when the event was recorded.", availability: .always),
        CapturedField(
            key: "detail.prompt",
            summary: "The text of the prompt you submitted, or the instruction an Agent tool call gave to a sub-agent.",
            availability: .fullCaptureOnly,
        ),
        CapturedField(key: "detail.result", summary: "The last message a sub-agent wrote when it stopped.", availability: .fullCaptureOnly),
        CapturedField(key: "detail.command", summary: "The shell command a tool was asked to run.", availability: .fullCaptureOnly),
        CapturedField(key: "detail.paths", summary: "The file, notebook or folder paths in the tool input.", availability: .fullCaptureOnly),
        CapturedField(key: "detail.error", summary: "The error text of a failed tool.", availability: .fullCaptureOnly),
        CapturedField(
            key: "detail.exit_status",
            summary: "The exit code of a failed Bash command, only when Claude Code reports one. It is a number, not text.",
            availability: .always,
        ),
    ]
}

public extension TabFile.Kind {
    var purpose: String {
        switch self {
        case .capture: "The capture mode chosen for the tab."
        case .events: "Every event recorded for the tab, with the fields listed above."
        case .failure: "Records the most recent hook event write failure."
        case .lock: "Marks the tab as open, so its files are not deleted while it is in use."
        }
    }
}
