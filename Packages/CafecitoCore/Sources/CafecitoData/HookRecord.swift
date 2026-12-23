import CafecitoCore
import Foundation

package struct HookRecord: Sendable {
    package let event: ActivityEvent
    package let isPayloadReadable: Bool

    package static func make(
        kind: ActivityEvent.Kind,
        payload: Data,
        captureMode: CaptureMode,
        timestamp: Date,
        decoder: JSONDecoder = JSONDecoder(),
    ) -> HookRecord? {
        guard captureMode != .off else { return nil }
        let fields = try? decoder.decode(Payload.self, from: payload)
        let event = ActivityEvent(
            timestamp: timestamp,
            kind: kind,
            sessionID: fields?.sessionID?.value,
            toolName: fields?.toolName?.value,
            toolUseID: fields?.toolUseID?.value,
            detail: captureMode == .full ? fields.flatMap(Self.detail) : nil,
            agentID: fields?.agentID?.value,
            durationMS: fields?.durationMS?.value,
            isInterrupt: fields?.isInterrupt?.value,
            notificationType: fields?.notificationType?.value,
            captureMode: captureMode,
        )
        return HookRecord(event: event, isPayloadReadable: fields != nil)
    }

    private static func detail(from payload: Payload) -> ActivityEvent.Detail? {
        let input = payload.toolInput?.value
        let paths = [input?.filePath, input?.notebookPath, input?.path].compactMap { cut($0?.value) }
        let detail = ActivityEvent.Detail(
            command: cut(input?.command?.value),
            error: cut(payload.error?.value),
            paths: paths.isEmpty ? nil : paths,
            prompt: cut(payload.prompt?.value),
        )
        return detail == ActivityEvent.Detail() ? nil : detail
    }

    private static func cut(_ text: String?) -> String? {
        text.map { String($0.prefix(ActivityEvent.Detail.textLimit)) }
    }
}

private struct Lenient<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? decoder.singleValueContainer().decode(Value.self)
    }
}

private struct Payload: Decodable {
    struct ToolInput: Decodable {
        let command: Lenient<String>?
        let filePath: Lenient<String>?
        let notebookPath: Lenient<String>?
        let path: Lenient<String>?

        private enum CodingKeys: String, CodingKey {
            case command
            case filePath = "file_path"
            case notebookPath = "notebook_path"
            case path
        }
    }

    let agentID: Lenient<String>?
    let durationMS: Lenient<Int>?
    let error: Lenient<String>?
    let isInterrupt: Lenient<Bool>?
    let notificationType: Lenient<String>?
    let prompt: Lenient<String>?
    let sessionID: Lenient<String>?
    let toolInput: Lenient<ToolInput>?
    let toolName: Lenient<String>?
    let toolUseID: Lenient<String>?

    private enum CodingKeys: String, CodingKey {
        case agentID = "agent_id"
        case durationMS = "duration_ms"
        case error
        case isInterrupt = "is_interrupt"
        case notificationType = "notification_type"
        case prompt
        case sessionID = "session_id"
        case toolInput = "tool_input"
        case toolName = "tool_name"
        case toolUseID = "tool_use_id"
    }
}
