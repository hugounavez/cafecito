import Foundation

public struct ToolCall: Sendable, Equatable {
    public enum Outcome: Sendable, Equatable {
        case running
        case succeeded
        case failed
        case interrupted
        case noResult
    }

    public let toolUseID: String?
    public let sessionID: String?
    public let agentID: String?
    public let firstSeenAt: Date
    public fileprivate(set) var toolName: String?
    public fileprivate(set) var outcome: Outcome
    public fileprivate(set) var resolvedAt: Date?
    public fileprivate(set) var durationMS: Int?
    public fileprivate(set) var detail: ActivityEvent.Detail?
    public fileprivate(set) var spawnedAgentID: String?
    public fileprivate(set) var spawnedAgentType: String?
    public fileprivate(set) var inputCaptureMode: CaptureMode?
    public fileprivate(set) var resultCaptureMode: CaptureMode?
}

public struct ToolCalls: Sendable, Equatable {
    public private(set) var all: [ToolCall] = []
    private var indexByToolUseID: [String: Int] = [:]
    private var runningIndices: Set<Int> = []

    public var hasRunning: Bool {
        !runningIndices.isEmpty
    }

    public init() {}

    public static func project(_ events: [ActivityEvent]) -> ToolCalls {
        events.reduce(into: ToolCalls()) { calls, event in calls.apply(event) }
    }

    public mutating func apply(_ event: ActivityEvent) {
        switch event.kind {
        case .toolStarted: start(event)
        case .toolFinished: resolve(event, as: .succeeded)
        case .toolFailed: resolve(event, as: event.isInterrupt == true ? .interrupted : .failed)
        case .turnFinished: abandonRunning { $0.sessionID == event.sessionID && $0.agentID == nil }
        case .sessionEnded: abandonRunning { $0.sessionID == event.sessionID }
        case .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .sessionStarted, .subagentStarted, .subagentStopped,
             .unknown: break
        }
    }

    private mutating func start(_ event: ActivityEvent) {
        guard let toolUseID = event.toolUseID, indexByToolUseID[toolUseID] == nil else { return }
        runningIndices.insert(all.count)
        append(event, outcome: .running)
    }

    private mutating func resolve(_ event: ActivityEvent, as outcome: ToolCall.Outcome) {
        guard let index = event.toolUseID.flatMap({ indexByToolUseID[$0] }) else {
            append(event, outcome: outcome)
            return
        }
        runningIndices.remove(index)
        all[index].outcome = outcome
        all[index].resolvedAt = event.timestamp
        all[index].toolName = event.toolName ?? all[index].toolName
        all[index].durationMS = event.durationMS ?? all[index].durationMS
        all[index].detail = all[index].detail?.merging(event.detail) ?? event.detail
        all[index].spawnedAgentID = event.spawnedAgentID ?? all[index].spawnedAgentID
        all[index].spawnedAgentType = event.spawnedAgentType ?? all[index].spawnedAgentType
        all[index].inputCaptureMode = Self.combined(all[index].inputCaptureMode, event.recordedCaptureMode)
        all[index].resultCaptureMode = event.recordedCaptureMode
    }

    private mutating func append(_ event: ActivityEvent, outcome: ToolCall.Outcome) {
        if let toolUseID = event.toolUseID {
            indexByToolUseID[toolUseID] = all.count
        }
        all.append(ToolCall(
            toolUseID: event.toolUseID,
            sessionID: event.sessionID,
            agentID: event.agentID,
            firstSeenAt: event.timestamp,
            toolName: event.toolName,
            outcome: outcome,
            resolvedAt: outcome == .running ? nil : event.timestamp,
            durationMS: event.durationMS,
            detail: event.detail,
            spawnedAgentID: event.spawnedAgentID,
            spawnedAgentType: event.spawnedAgentType,
            inputCaptureMode: event.recordedCaptureMode,
            resultCaptureMode: outcome == .running ? nil : event.recordedCaptureMode,
        ))
    }

    private static func combined(_ first: CaptureMode?, _ second: CaptureMode?) -> CaptureMode? {
        if first == .full || second == .full { return .full }
        return first == second ? first : nil
    }

    private mutating func abandonRunning(where isAbandoned: (ToolCall) -> Bool) {
        for index in runningIndices.filter({ isAbandoned(all[$0]) }) {
            runningIndices.remove(index)
            all[index].outcome = .noResult
        }
    }
}
