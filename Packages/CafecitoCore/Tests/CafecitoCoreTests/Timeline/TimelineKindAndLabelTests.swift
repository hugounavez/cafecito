@testable import CafecitoCore
import Foundation
import Testing

@Suite("TimelineKind and relative labels")
struct TimelineKindAndLabelTests {
    @Test(
        arguments: [
            (event: ActivityEvent.Kind.compactionStarted, expected: TimelineKind.other),
            (event: ActivityEvent.Kind.notification, expected: TimelineKind.attention),
            (event: ActivityEvent.Kind.permissionRequested, expected: TimelineKind.attention),
            (event: ActivityEvent.Kind.promptSubmitted, expected: TimelineKind.prompt),
            (event: ActivityEvent.Kind.sessionEnded, expected: TimelineKind.stop),
            (event: ActivityEvent.Kind.sessionStarted, expected: TimelineKind.other),
            (event: ActivityEvent.Kind.subagentStarted, expected: TimelineKind.subagent),
            (event: ActivityEvent.Kind.subagentStopped, expected: TimelineKind.subagent),
            (event: ActivityEvent.Kind.toolFailed, expected: TimelineKind.toolFailed),
            (event: ActivityEvent.Kind.toolFinished, expected: TimelineKind.tool),
            (event: ActivityEvent.Kind.toolStarted, expected: TimelineKind.tool),
            (event: ActivityEvent.Kind.turnFinished, expected: TimelineKind.stop),
            (event: ActivityEvent.Kind.unknown("x"), expected: TimelineKind.other),
        ],
    )
    func `every event kind maps to its timeline kind`(_ mapping: (event: ActivityEvent.Kind, expected: TimelineKind)) {
        #expect(TimelineKind(mapping.event) == mapping.expected)
    }

    @Test func `tool failed is the highest severity and other the lowest`() {
        #expect(TimelineKind.toolFailed > TimelineKind.other)
        #expect(TimelineKind.allCases.max() == .toolFailed)
        #expect(TimelineKind.allCases.min() == .other)
    }

    @Test(
        arguments: [
            (seconds: 0.0, expected: "now"),
            (seconds: -0.4, expected: "now"),
            (seconds: 1.0, expected: "-1s"),
            (seconds: 30.0, expected: "-30s"),
            (seconds: 60.0, expected: "-1m"),
            (seconds: 90.0, expected: "-1m 30s"),
            (seconds: 300.0, expected: "-5m"),
            (seconds: 3600.0, expected: "-1h"),
            (seconds: 5400.0, expected: "-1h 30m"),
            (seconds: 86400.0, expected: "-1d"),
            (seconds: 172_800.0, expected: "-2d"),
            (seconds: 108_000.0, expected: "-1d 6h"),
            (seconds: Double.infinity, expected: "now"),
            (seconds: Double.nan, expected: "now"),
        ],
    )
    func `relative label formats seconds before end`(_ sample: (seconds: TimeInterval, expected: String)) {
        #expect(TimelineScale.relativeLabel(secondsBeforeEnd: sample.seconds) == sample.expected)
    }
}
