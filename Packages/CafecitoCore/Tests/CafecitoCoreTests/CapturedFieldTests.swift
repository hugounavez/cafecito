@testable import CafecitoCore
import Foundation
import Testing

@Suite("Captured fields")
struct CapturedFieldTests {
    private let fullEvent = ActivityEvent(
        timestamp: Date(timeIntervalSince1970: 1),
        kind: .toolFailed,
        sessionID: "s",
        toolName: "Bash",
        toolUseID: "t",
        detail: ActivityEvent.Detail(command: "c", error: "e", exitStatus: 1, paths: ["p"], prompt: "q", result: "r"),
        agentID: "a",
        durationMS: 2,
        isInterrupt: true,
        notificationType: "n",
        agentType: "t",
        spawnedAgentID: "sa",
        spawnedAgentType: "st",
        captureMode: .full,
    )

    @Test func `lists exactly the keys an event can be written with`() throws {
        let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(fullEvent)) as? [String: Any])
        let detail = try #require(object["detail"] as? [String: Any])
        let written = Set(object.keys.filter { $0 != "detail" } + detail.keys.map { "detail.\($0)" })

        #expect(Set(CapturedField.all.map(\.key)) == written)
        #expect(Set(CapturedField.all.map(\.key)).count == CapturedField.all.count)
    }

    @Test func `fails when an event or its detail gains a property that was not listed`() throws {
        let detail = try #require(fullEvent.detail)
        let eventProperties = Mirror(reflecting: fullEvent).children.count
        let detailProperties = Mirror(reflecting: detail).children.count

        #expect(eventProperties == CapturedField.all.count { !$0.key.hasPrefix("detail.") } + 1)
        #expect(detailProperties == CapturedField.all.count { $0.key.hasPrefix("detail.") })
    }

    @Test func `off records no field`() {
        #expect(CapturedField.all.allSatisfy { !$0.isRecorded(in: .off) })
    }

    @Test func `metadata only records every field except the text`() {
        let recorded = CapturedField.all.filter { $0.isRecorded(in: .metadataOnly) }
        #expect(recorded.allSatisfy { $0.availability == .always })
        #expect(recorded.count == CapturedField.all.count { $0.availability == .always })
    }

    @Test func `full records the text but not a field the recorder never writes`() {
        let skipped = CapturedField.all.filter { !$0.isRecorded(in: .full) }
        #expect(skipped.map(\.key) == ["detail.exit_status"])
    }

    @Test func `every kind of tab file says what it holds`() {
        #expect(TabFile.Kind.allCases.allSatisfy { !$0.purpose.isEmpty })
    }
}
