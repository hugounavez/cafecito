@testable import CafecitoCore
import Foundation
import Testing

@Suite("ToolCalls")
struct ToolCallsTests {
    @Test func `no events means no calls`() {
        #expect(ToolCalls.project([]).all.isEmpty)
    }

    @Test func `started call is running`() {
        let calls = ToolCalls.project([event(.toolStarted, at: 1, id: "a")]).all
        #expect(calls.map(\.outcome) == [.running])
        #expect(calls.first?.firstSeenAt == date(1))
        #expect(calls.first?.resolvedAt == nil)
    }

    @Test func `finished call succeeds with the reported duration`() {
        let calls = ToolCalls.project([
            event(.toolStarted, at: 1, id: "a"),
            event(.toolFinished, at: 9, id: "a", duration: 40),
        ]).all
        #expect(calls.map(\.outcome) == [.succeeded])
        #expect(calls.first?.durationMS == 40)
        #expect(calls.first?.firstSeenAt == date(1))
        #expect(calls.first?.resolvedAt == date(9))
    }

    @Test(arguments: [
        (Bool?.none, ToolCall.Outcome.failed),
        (false, .failed),
        (true, .interrupted),
    ])
    func `failure outcome depends on the interrupt flag`(isInterrupt: Bool?, outcome: ToolCall.Outcome) {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "a"),
            event(.toolFailed, id: "a", isInterrupt: isInterrupt),
        ]).all
        #expect(calls.map(\.outcome) == [outcome])
    }

    @Test func `parallel calls pair by tool use id and keep start order`() {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "a"),
            event(.toolStarted, id: "b"),
            event(.toolFailed, id: "b"),
            event(.toolStarted, id: "c"),
            event(.toolFinished, id: "a"),
        ]).all
        #expect(calls.map(\.toolUseID) == ["a", "b", "c"])
        #expect(calls.map(\.outcome) == [.succeeded, .failed, .running])
    }

    @Test(arguments: [ActivityEvent.Kind.toolFinished, .toolFailed])
    func `result without a start still makes a call`(kind: ActivityEvent.Kind) {
        let calls = ToolCalls.project([event(kind, at: 3, id: "a")]).all
        #expect(calls.count == 1)
        #expect(calls.first?.outcome != .running)
        #expect(calls.first?.resolvedAt == date(3))
    }

    @Test func `results without a tool use id stay separate`() {
        let calls = ToolCalls.project([event(.toolFinished), event(.toolFailed)]).all
        #expect(calls.map(\.outcome) == [.succeeded, .failed])
    }

    @Test func `start without a tool use id is ignored`() {
        #expect(ToolCalls.project([event(.toolStarted)]).all.isEmpty)
    }

    @Test func `repeated start does not add or reopen a call`() {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "a"),
            event(.toolFinished, id: "a"),
            event(.toolStarted, id: "a"),
        ]).all
        #expect(calls.map(\.outcome) == [.succeeded])
    }

    @Test func `result keeps detail from the start and adds its own`() {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "a", detail: ActivityEvent.Detail(command: "make", paths: ["/a"])),
            event(.toolFailed, id: "a", detail: ActivityEvent.Detail(error: "exit 2")),
        ]).all
        #expect(calls.first?.detail == ActivityEvent.Detail(command: "make", error: "exit 2", paths: ["/a"]))
    }

    @Test func `merging detail loses no field from either side`() {
        let full = ActivityEvent.Detail(command: "make", error: "boom", exitStatus: 2, paths: ["/a"], prompt: "build", result: "done")
        #expect(Mirror(reflecting: full).children.allSatisfy { !"\($0.value)".hasPrefix("nil") })
        #expect(full.merging(nil) == full)
        #expect(full.merging(ActivityEvent.Detail()) == full)
        #expect(ActivityEvent.Detail().merging(full) == full)
    }

    @Test func `result without detail or name keeps those of the start`() {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "a", name: "Bash", detail: ActivityEvent.Detail(command: "make")),
            event(.toolFinished, id: "a"),
        ]).all
        #expect(calls.first?.toolName == "Bash")
        #expect(calls.first?.detail == ActivityEvent.Detail(command: "make"))
    }

    @Test func `finished turn leaves open main agent calls without a result`() {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "main", session: "s"),
            event(.toolStarted, id: "sub", session: "s", agent: "x"),
            event(.toolStarted, id: "other", session: "t"),
            event(.turnFinished, at: 5, session: "s"),
        ]).all
        #expect(calls.map(\.outcome) == [.noResult, .running, .running])
        #expect(calls.first?.resolvedAt == nil)
    }

    @Test func `ended session leaves all its open calls without a result`() {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "main", session: "s"),
            event(.toolStarted, id: "sub", session: "s", agent: "x"),
            event(.toolStarted, id: "other", session: "t"),
            event(.sessionEnded, session: "s"),
        ]).all
        #expect(calls.map(\.outcome) == [.noResult, .noResult, .running])
    }

    @Test func `late result replaces no result`() {
        let calls = ToolCalls.project([
            event(.toolStarted, id: "a"),
            event(.turnFinished),
            event(.toolFinished, id: "a"),
        ]).all
        #expect(calls.map(\.outcome) == [.succeeded])
    }

    @Test(arguments: [
        ActivityEvent.Kind.compactionStarted, .notification, .permissionRequested, .promptSubmitted,
        .sessionStarted, .unknown("future"),
    ])
    func `events that are not about a result leave calls unchanged`(kind: ActivityEvent.Kind) {
        var calls = ToolCalls.project([event(.toolStarted, id: "a")])
        let before = calls
        calls.apply(event(kind, id: "a"))
        #expect(calls == before)
    }

    @Test func `ten thousand events project to one call per tool use`() {
        let log = (0 ..< 5000).flatMap { number in
            [event(.toolStarted, id: "\(number)"), event(.toolFinished, id: "\(number)")]
        }
        let calls = ToolCalls.project(log).all
        #expect(calls.count == 5000)
        #expect(calls.allSatisfy { $0.outcome == .succeeded })
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    private func event(
        _ kind: ActivityEvent.Kind,
        at seconds: TimeInterval = 0,
        id: String? = nil,
        session: String? = nil,
        agent: String? = nil,
        name: String? = nil,
        duration: Int? = nil,
        isInterrupt: Bool? = nil,
        detail: ActivityEvent.Detail? = nil,
    ) -> ActivityEvent {
        ActivityEvent(
            timestamp: date(seconds),
            kind: kind,
            sessionID: session,
            toolName: name,
            toolUseID: id,
            detail: detail,
            agentID: agent,
            durationMS: duration,
            isInterrupt: isInterrupt,
        )
    }
}
