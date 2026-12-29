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
            case notPartOfEvent
            case notReported
        }

        public let name: Name
        public let value: Value

        public var id: Name { name }
    }

    public struct FilePath: Sendable, Equatable, Identifiable {
        public let id: Int
        public let raw: String
        public let display: String
    }

    private struct Source {
        var detail: ActivityEvent.Detail?
        var expectsExitStatus = false
    }

    private static let toolsWithoutCommand: Set<String> = ["Edit", "NotebookEdit", "Read", "Write"]

    public let date: Date
    public let fields: [Field]
    public let filePaths: [FilePath]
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
        filePaths = (source.detail?.paths ?? []).enumerated().map { FilePath(id: $0.offset, raw: $0.element, display: Self.visible($0.element)) }
        fields = Field.Name.allCases.map { Field(name: $0, value: Self.value(of: $0, in: source)) }
    }

    private static func source(of event: ActivityEvent) -> Source {
        Source(detail: event.detail)
    }

    private static func source(of delegation: Delegation) -> Source {
        Source(detail: ActivityEvent.Detail(
            error: delegation.call.detail?.error,
            prompt: delegation.call.detail?.prompt,
            result: delegation.result,
        ))
    }

    private static func source(of call: ToolCall) -> Source {
        Source(
            detail: call.detail,
            expectsExitStatus: call.toolName.map { !toolsWithoutCommand.contains($0) } ?? true,
        )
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
        if name == .exitStatus && source.expectsExitStatus { return .notReported }
        return .notPartOfEvent
    }

    public static func visible(_ text: String) -> String {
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
