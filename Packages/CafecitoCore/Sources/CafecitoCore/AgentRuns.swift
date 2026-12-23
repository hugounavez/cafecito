import Foundation

public struct AgentLane: Sendable, Equatable {
    public enum Link: Sendable, Equatable {
        case confirmed
        case inferred
        case unlinked
    }

    public enum Outcome: Sendable, Equatable {
        case running
        case finished
        case noResult
    }

    public let agentID: String
    public let sessionID: String?
    public fileprivate(set) var agentType: String?
    public fileprivate(set) var startedAt: Date?
    public fileprivate(set) var stoppedAt: Date?
    public fileprivate(set) var parentAgentID: String?
    public fileprivate(set) var delegatingToolUseID: String?
    public fileprivate(set) var link: Link
    public fileprivate(set) var outcome: Outcome
    public fileprivate(set) var toolUseIDs: [String]
    public fileprivate(set) var result: String?
    public fileprivate(set) var resultCaptureMode: CaptureMode?

    public var toolCallCount: Int {
        toolUseIDs.count
    }
}

public struct AgentRuns: Sendable, Equatable {
    private struct Call: Sendable, Equatable {
        let toolUseID: String
        let sessionID: String?
        let contextAgentID: String?
        var requestedType: String?
        var spawnedAgentID: String?
        var returned = false
        var laneID: String?
    }

    public private(set) var lanes: [AgentLane] = []
    private var laneIndex: [String: Int] = [:]
    private var calls: [Call] = []
    private var callIndex: [String: Int] = [:]

    public init() {}

    public static func project(_ events: [ActivityEvent]) -> AgentRuns {
        events.reduce(into: AgentRuns()) { runs, event in runs.apply(event) }
    }

    public func lane(agentID: String?) -> AgentLane? {
        agentID.flatMap { laneIndex[$0] }.map { lanes[$0] }
    }

    public func lane(delegatedBy toolUseID: String?) -> AgentLane? {
        guard let toolUseID else { return nil }
        return lanes.first { $0.delegatingToolUseID == toolUseID }
    }

    public func depth(of agentID: String?) -> Int {
        guard var current = agentID else { return 0 }
        var seen: Set<String> = [current]
        var depth = 1
        while let parent = lane(agentID: current)?.parentAgentID, seen.insert(parent).inserted {
            depth += 1
            current = parent
        }
        return depth
    }

    public mutating func apply(_ event: ActivityEvent) {
        switch event.kind {
        case .toolStarted, .toolFinished, .toolFailed: applyTool(event)
        case .subagentStarted: applyStart(event)
        case .subagentStopped: applyStop(event)
        case .sessionEnded: closeLanes(of: event.sessionID)
        case .compactionStarted, .notification, .permissionRequested, .promptSubmitted, .sessionStarted,
             .turnFinished, .unknown: break
        }
    }

    private mutating func applyTool(_ event: ActivityEvent) {
        if event.toolName == ActivityEvent.agentToolName {
            applyAgentCall(event)
        }
        guard let agentID = event.agentID else { return }
        let index = ensureLane(agentID, event)
        note(event, in: index)
        if let toolUseID = event.toolUseID, !lanes[index].toolUseIDs.contains(toolUseID) {
            lanes[index].toolUseIDs.append(toolUseID)
        }
    }

    private mutating func applyAgentCall(_ event: ActivityEvent) {
        guard let toolUseID = event.toolUseID else { return }
        let index: Int
        if let existing = callIndex[toolUseID] {
            index = existing
        } else {
            index = calls.count
            callIndex[toolUseID] = index
            calls.append(Call(toolUseID: toolUseID, sessionID: event.sessionID, contextAgentID: event.agentID))
        }
        calls[index].requestedType = event.spawnedAgentType ?? calls[index].requestedType
        guard event.kind != .toolStarted else { return }
        calls[index].returned = true
        if let spawned = event.spawnedAgentID {
            confirm(index, as: spawned)
        }
    }

    private mutating func applyStart(_ event: ActivityEvent) {
        guard let agentID = event.agentID else { return }
        let index = ensureLane(agentID, event)
        lanes[index].startedAt = lanes[index].startedAt ?? event.timestamp
        lanes[index].agentType = event.agentType ?? lanes[index].agentType
    }

    private mutating func applyStop(_ event: ActivityEvent) {
        guard let agentID = event.agentID else { return }
        let index = ensureLane(agentID, event)
        note(event, in: index)
        lanes[index].stoppedAt = event.timestamp
        lanes[index].outcome = .finished
        lanes[index].result = event.detail?.result
        lanes[index].resultCaptureMode = event.recordedCaptureMode
    }

    private mutating func closeLanes(of sessionID: String?) {
        for index in lanes.indices where lanes[index].outcome == .running && lanes[index].sessionID == sessionID {
            lanes[index].outcome = .noResult
        }
    }

    private mutating func note(_ event: ActivityEvent, in index: Int) {
        lanes[index].agentType = lanes[index].agentType ?? event.agentType
    }

    private mutating func ensureLane(_ agentID: String, _ event: ActivityEvent) -> Int {
        if let index = laneIndex[agentID] { return index }
        let index = lanes.count
        laneIndex[agentID] = index
        lanes.append(AgentLane(
            agentID: agentID,
            sessionID: event.sessionID,
            agentType: event.agentType,
            link: .unlinked,
            outcome: .running,
            toolUseIDs: [],
        ))
        if let call = calls.firstIndex(where: { $0.spawnedAgentID == agentID }) {
            attach(call, to: index, as: .confirmed)
        } else if let call = oldestUnclaimedCall(for: lanes[index]) {
            attach(call, to: index, as: .inferred)
        }
        return index
    }

    private func oldestUnclaimedCall(for lane: AgentLane) -> Int? {
        calls.firstIndex { call in
            call.laneID == nil
                && call.spawnedAgentID == nil
                && !call.returned
                && call.contextAgentID != lane.agentID
                && call.sessionID == lane.sessionID
                && (call.requestedType == nil || lane.agentType == nil || call.requestedType == lane.agentType)
                && isRunningContext(call.contextAgentID)
        }
    }

    private func isRunningContext(_ agentID: String?) -> Bool {
        guard let agentID else { return true }
        return lane(agentID: agentID).map { $0.outcome == .running } ?? true
    }

    private mutating func attach(_ call: Int, to lane: Int, as link: AgentLane.Link) {
        calls[call].laneID = lanes[lane].agentID
        lanes[lane].delegatingToolUseID = calls[call].toolUseID
        lanes[lane].parentAgentID = calls[call].contextAgentID
        lanes[lane].link = link
    }

    private mutating func detach(lane: Int) {
        if let call = lanes[lane].delegatingToolUseID.flatMap({ callIndex[$0] }) {
            calls[call].laneID = nil
        }
        lanes[lane].delegatingToolUseID = nil
        lanes[lane].parentAgentID = nil
        lanes[lane].link = .unlinked
    }

    private mutating func confirm(_ call: Int, as agentID: String) {
        calls[call].spawnedAgentID = agentID
        let guessed = calls[call].laneID.flatMap { laneIndex[$0] }
        guard let target = laneIndex[agentID] else {
            if let guessed { detach(lane: guessed) }
            return
        }
        if guessed == target {
            lanes[target].link = .confirmed
            return
        }
        let displaced = lanes[target].delegatingToolUseID.flatMap { callIndex[$0] }
        if lanes[target].link == .confirmed, displaced != nil { return }
        if let guessed { detach(lane: guessed) }
        if let displaced {
            detach(lane: target)
            if let guessed { attach(displaced, to: guessed, as: .inferred) }
        }
        attach(call, to: target, as: .confirmed)
    }
}
