import Foundation

public struct EventInspection: Sendable, Equatable {
    public struct Field: Sendable, Equatable, Identifiable {
        public enum Name: CaseIterable, Sendable {
            case command
            case paths
            case exitStatus
            case error
            case prompt
            case result
        }

        public enum Value: Sendable, Equatable {
            case recorded(String, mayBeCut: Bool)
            case notCaptured
            case unknownCapture
            case noneRecorded
            case notPartOfEvent
            case notReported
        }

        public let name: Name
        public let value: Value

        public var id: Name { name }
    }

    private struct Source {
        var detail: ActivityEvent.Detail?
        var applicable: Set<Field.Name> = []
        var inputCaptureMode: CaptureMode?
        var resultCaptureMode: CaptureMode?
        var agentResultCaptureMode: CaptureMode?
    }

    private static let toolsWithoutCommand: Set<String> = ["Edit", "NotebookEdit", "Read", "Write"]
    private static let toolsWithoutPaths: Set<String> = ["Bash"]

    public let date: Date
    public let fields: [Field]
    private let content: ActivityFeed.Row.Content

    public var title: String {
        Self.visible(FeedRowText(content).title)
    }

    public var subtitle: String? {
        FeedRowText(content).subtitle
    }

    public init?(_ content: ActivityFeed.Row.Content) {
        let source: Source
        switch content {
        case let .event(event):
            date = event.timestamp
            source = Self.source(of: event)
        case let .toolCall(call):
            date = call.firstSeenAt
            source = Self.source(of: call)
        case let .delegation(delegation):
            date = delegation.call.firstSeenAt
            source = Self.source(of: delegation)
        case .quiet:
            return nil
        }
        self.content = content
        fields = Field.Name.allCases.map { Field(name: $0, value: Self.value(of: $0, in: source)) }
    }

    private static func source(of event: ActivityEvent) -> Source {
        let applicable: Set<Field.Name> = switch event.kind {
        case .promptSubmitted: [.prompt]
        case .permissionRequested: inputs(of: event.toolName)
        case .subagentStopped: [.result]
        case .compactionStarted, .notification, .sessionEnded, .sessionStarted, .subagentStarted, .toolFailed,
             .toolFinished, .toolStarted, .turnFinished, .unknown: []
        }
        return Source(
            detail: event.detail,
            applicable: applicable,
            inputCaptureMode: event.recordedCaptureMode,
            resultCaptureMode: event.recordedCaptureMode,
            agentResultCaptureMode: event.recordedCaptureMode,
        )
    }

    private static func source(of delegation: Delegation) -> Source {
        let call = delegation.call
        var applicable: Set<Field.Name> = [.prompt]
        if delegation.lane?.stoppedAt != nil {
            applicable.insert(.result)
        }
        if call.outcome == .failed || call.outcome == .interrupted {
            applicable.insert(.error)
        }
        return Source(
            detail: ActivityEvent.Detail(error: call.detail?.error, prompt: call.detail?.prompt, result: delegation.result),
            applicable: applicable,
            inputCaptureMode: call.inputCaptureMode,
            resultCaptureMode: call.resultCaptureMode,
            agentResultCaptureMode: delegation.lane?.resultCaptureMode,
        )
    }

    private static func source(of call: ToolCall) -> Source {
        var applicable = inputs(of: call.toolName)
        if applicable.contains(.command) {
            applicable.insert(.exitStatus)
        }
        if call.outcome == .failed || call.outcome == .interrupted {
            applicable.insert(.error)
        }
        return Source(
            detail: call.detail,
            applicable: applicable,
            inputCaptureMode: call.inputCaptureMode,
            resultCaptureMode: call.resultCaptureMode,
        )
    }

    private static func inputs(of toolName: String?) -> Set<Field.Name> {
        var inputs: Set<Field.Name> = [.command, .paths]
        guard let toolName else { return inputs }
        if toolsWithoutCommand.contains(toolName) { inputs.remove(.command) }
        if toolsWithoutPaths.contains(toolName) { inputs.remove(.paths) }
        return inputs
    }

    private static func value(of name: Field.Name, in source: Source) -> Field.Value {
        let found: [String?] = switch name {
        case .command: [source.detail?.command]
        case .paths: source.detail?.paths ?? []
        case .exitStatus: [source.detail?.exitStatus.map(String.init)]
        case .error: [source.detail?.error]
        case .prompt: [source.detail?.prompt]
        case .result: [source.detail?.result]
        }
        let texts = found.compactMap(\.self)
        if !texts.isEmpty {
            return .recorded(
                visible(texts.joined(separator: "\n")),
                mayBeCut: texts.contains { $0.count >= ActivityEvent.Detail.textLimit },
            )
        }
        guard source.applicable.contains(name) else { return .notPartOfEvent }
        if name == .exitStatus { return .notReported }
        let mode = switch name {
        case .error: source.resultCaptureMode
        case .result: source.agentResultCaptureMode
        case .command, .paths, .exitStatus, .prompt: source.inputCaptureMode
        }
        return switch mode {
        case .full: .noneRecorded
        case .metadataOnly, .off: .notCaptured
        case nil: .unknownCapture
        }
    }

    private static func visible(_ text: String) -> String {
        text.replacing("\r\n", with: "\n").unicodeScalars.reduce(into: "") { result, scalar in
            if isHidden(scalar) {
                result += "\\u{\(String(scalar.value, radix: 16, uppercase: true))}"
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
    }

    private static func isHidden(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "\n" || scalar == "\t" { return false }
        return scalar.properties.generalCategory == .control || scalar.properties.isBidiControl
    }
}
