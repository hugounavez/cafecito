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
        let isAgentCall = fields?.toolName?.value == ActivityEvent.agentToolName
        let event = ActivityEvent(
            timestamp: timestamp,
            kind: kind,
            sessionID: fields?.sessionID?.value,
            toolName: fields?.toolName?.value,
            toolUseID: fields?.toolUseID?.value,
            detail: fields.flatMap { Self.detail(from: $0, kind: kind, captureMode: captureMode) },
            agentID: fields?.agentID?.value,
            durationMS: fields?.durationMS?.value,
            isInterrupt: fields?.isInterrupt?.value,
            notificationType: fields?.notificationType?.value,
            agentType: fields?.agentType?.value,
            spawnedAgentID: isAgentCall ? fields?.toolResponse?.value?.agentID?.value : nil,
            spawnedAgentType: isAgentCall ? fields?.toolInput?.value?.subagentType?.value : nil,
            captureMode: captureMode,
        )
        return HookRecord(event: event, isPayloadReadable: fields != nil)
    }

    private static let exitCodePrefix = "Exit code "

    private static func exitStatus(from payload: Payload, kind: ActivityEvent.Kind) -> Int? {
        guard kind == .toolFailed, payload.toolName?.value == ActivityEvent.shellToolName,
              let error = payload.error?.value, error.hasPrefix(exitCodePrefix)
        else { return nil }
        let digits = error.dropFirst(exitCodePrefix.count).prefix { $0.isASCII && $0.isNumber }
        return Int(digits)
    }

    private static func detail(from payload: Payload, kind: ActivityEvent.Kind, captureMode: CaptureMode) -> ActivityEvent.Detail? {
        let exitStatus = exitStatus(from: payload, kind: kind)
        guard captureMode == .full else {
            return exitStatus.map { ActivityEvent.Detail(exitStatus: $0) }
        }
        let input = payload.toolInput?.value
        let isAgentCall = payload.toolName?.value == ActivityEvent.agentToolName
        let paths = [input?.filePath, input?.notebookPath, input?.path].compactMap { cut($0?.value) }
        let detail = ActivityEvent.Detail(
            command: cut(input?.command?.value),
            error: cut(payload.error?.value),
            exitStatus: exitStatus,
            paths: paths.isEmpty ? nil : paths,
            prompt: cut(payload.prompt?.value ?? (isAgentCall ? input?.prompt?.value : nil)),
            result: kind == .subagentStopped ? cut(payload.lastAssistantMessage?.value) : nil,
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
        let prompt: Lenient<String>?
        let subagentType: Lenient<String>?

        private enum CodingKeys: String, CodingKey {
            case command
            case filePath = "file_path"
            case notebookPath = "notebook_path"
            case path
            case prompt
            case subagentType = "subagent_type"
        }
    }

    struct ToolResponse: Decodable {
        let agentID: Lenient<String>?

        private enum CodingKeys: String, CodingKey {
            case agentID = "agentId"
        }
    }

    let agentID: Lenient<String>?
    let agentType: Lenient<String>?
    let durationMS: Lenient<Int>?
    let error: Lenient<String>?
    let isInterrupt: Lenient<Bool>?
    let lastAssistantMessage: Lenient<String>?
    let notificationType: Lenient<String>?
    let prompt: Lenient<String>?
    let sessionID: Lenient<String>?
    let toolInput: Lenient<ToolInput>?
    let toolName: Lenient<String>?
    let toolResponse: Lenient<ToolResponse>?
    let toolUseID: Lenient<String>?

    private enum CodingKeys: String, CodingKey {
        case agentID = "agent_id"
        case agentType = "agent_type"
        case durationMS = "duration_ms"
        case error
        case isInterrupt = "is_interrupt"
        case lastAssistantMessage = "last_assistant_message"
        case notificationType = "notification_type"
        case prompt
        case sessionID = "session_id"
        case toolInput = "tool_input"
        case toolName = "tool_name"
        case toolResponse = "tool_response"
        case toolUseID = "tool_use_id"
    }
}
