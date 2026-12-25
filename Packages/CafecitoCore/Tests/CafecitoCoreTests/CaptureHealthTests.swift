@testable import CafecitoCore
import Foundation
import Testing

@Suite("CaptureHealth")
struct CaptureHealthTests {
    private let start = Date(timeIntervalSince1970: 1000)

    @Test func `has no reasons when everything works`() {
        let health = CaptureHealth(inputs())

        #expect(health.reasons.isEmpty)
        #expect(health.isHealthy)
    }

    @Test func `reports a missing recorder`() {
        #expect(CaptureHealth(inputs(recorder: .missing)).reasons == [.recorderMissing])
    }

    @Test func `reports a recorder that cannot be run`() {
        #expect(CaptureHealth(inputs(recorder: .notExecutable)).reasons == [.recorderNotExecutable])
    }

    @Test func `reports an event file that cannot be written`() {
        #expect(CaptureHealth(inputs(writable: false)).reasons == [.eventFileNotWritable])
    }

    @Test func `reports a capture mode that is not known`() {
        let health = CaptureHealth(inputs(mode: .some(nil)))

        #expect(health.reasons == [.captureModeUnknown])
        #expect(!health.isHealthy)
    }

    @Test func `notes that capture is off without calling it a fault`() {
        let health = CaptureHealth(inputs(mode: .off))

        #expect(health.reasons == [.captureOff])
        #expect(health.isHealthy)
    }

    @Test func `reports no event after claude ran past the grace period`() {
        let health = CaptureHealth(inputs(running: start, now: start + 40))

        #expect(health.reasons == [.noEventSinceClaudeStarted(40)])
        #expect(!health.isHealthy)
    }

    @Test func `waits for the grace period before reporting`() {
        #expect(CaptureHealth(inputs(running: start, now: start + 14)).reasons.isEmpty)
        #expect(CaptureHealth(inputs(running: start, now: start + 15)).reasons == [.noEventSinceClaudeStarted(15)])
    }

    @Test func `accepts an event that arrived after claude started`() {
        let health = CaptureHealth(inputs(last: start + 2, running: start, now: start + 600))

        #expect(health.reasons.isEmpty)
    }

    @Test func `ignores an event from before claude started`() {
        let health = CaptureHealth(inputs(last: start - 5, running: start, now: start + 30))

        #expect(health.reasons == [.noEventSinceClaudeStarted(30)])
    }

    @Test func `does not expect events when capture is off or unknown`() {
        #expect(CaptureHealth(inputs(mode: .off, running: start, now: start + 60)).reasons == [.captureOff])
        #expect(CaptureHealth(inputs(mode: .some(nil), running: start, now: start + 60)).reasons == [.captureModeUnknown])
    }

    @Test func `does not expect events when no claude process is seen`() {
        #expect(CaptureHealth(inputs(running: nil, now: start + 600)).reasons.isEmpty)
    }

    @Test func `reports skipped lines`() {
        #expect(CaptureHealth(inputs(skipped: 3)).reasons == [.unreadableLines(3)])
    }

    @Test func `lists every reason that applies`() {
        let health = CaptureHealth(inputs(recorder: .missing, writable: false, skipped: 1))

        #expect(health.reasons == [.recorderMissing, .eventFileNotWritable, .unreadableLines(1)])
    }

    @Test func `words the missing event as unknown cause`() {
        let message = CaptureHealth.Reason.noEventSinceClaudeStarted(90).message

        #expect(message.contains("1 min"))
        #expect(message.contains("cannot tell which"))
        #expect(!message.contains("blocked"))
    }

    @Test func `words the skipped lines in singular and plural`() {
        #expect(CaptureHealth.Reason.unreadableLines(1).message == "1 unreadable activity line skipped")
        #expect(CaptureHealth.Reason.unreadableLines(2).message == "2 unreadable activity lines skipped")
    }

    @Test func `gives every reason a severity and a message`() {
        let reasons: [CaptureHealth.Reason] = [
            .recorderMissing, .recorderNotExecutable, .eventFileNotWritable, .captureModeUnknown,
            .captureOff, .noEventSinceClaudeStarted(20), .unreadableLines(2),
        ]

        #expect(reasons.map(\.severity) == [.problem, .problem, .problem, .problem, .note, .warning, .warning])
        #expect(reasons.allSatisfy { !$0.message.isEmpty })
    }

    @Test func `reports missing Python and hook write failures as visible problems`() {
        var input = inputs()
        input.pythonIsAvailable = false
        input.hookWriteFailure = "disk full"
        let reasons = CaptureHealth(input).visibleReasons
        #expect(reasons == [.pythonMissing, .hookWriteFailed("disk full")])
        #expect(reasons.map(\.severity) == [.problem, .problem])
        #expect(reasons.map(\.message) == [
            "python3 was not found, so Cafecito cannot record claude activity. Install the Xcode command line tools or python3.",
            "A hook could not write an event: disk full",
        ])
        #expect(Set(reasons.map(\.id)).count == 2)
    }

    private func inputs(
        recorder: CaptureHealth.RecorderState = .ready,
        writable: Bool = true,
        mode: CaptureMode?? = .full,
        last: Date? = nil,
        running: Date? = nil,
        skipped: Int = 0,
        now: Date? = nil,
    ) -> CaptureHealth.Inputs {
        CaptureHealth.Inputs(
            recorder: recorder,
            eventFileIsWritable: writable,
            captureMode: mode ?? nil,
            lastEventAt: last,
            claudeRunningSince: running,
            skippedLineCount: skipped,
            now: now ?? start,
        )
    }
}

@Suite("CaptureHealth identity")
struct CaptureHealthIdentityTests {
    @Test func `a reason keeps its identity while its numbers change`() {
        #expect(CaptureHealth.Reason.noEventSinceClaudeStarted(20).id == CaptureHealth.Reason.noEventSinceClaudeStarted(21).id)
        #expect(CaptureHealth.Reason.unreadableLines(1).id != CaptureHealth.Reason.recorderMissing.id)
    }
}
