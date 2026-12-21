import CafecitoCore
import Testing

@Suite("CaptureState")
struct CaptureStateTests {
    @Test(arguments: [(CaptureMode.full, true), (.metadataOnly, true), (.off, false)])
    func `applied mode is in effect without a message`(mode: CaptureMode, records: Bool) {
        let state = CaptureState.applied(mode)

        #expect(state.inEffect == mode)
        #expect(state.isRecording == records)
        #expect(state.failureMessage == nil)
    }

    @Test(arguments: [
        (CaptureMode?.some(.full), true, "This tab is still capturing in full."),
        (.some(.metadataOnly), true, "This tab is still capturing metadata."),
        (.some(.off), false, "Capture is off for this tab."),
        (nil, false, "Nothing is being recorded for this tab."),
    ])
    func `a failure says what is still recorded`(inEffect: CaptureMode?, records: Bool, outcome: String) {
        let state = CaptureState.failed(requested: .off, inEffect: inEffect, reason: "Disk full.")

        #expect(state.inEffect == inEffect)
        #expect(state.isRecording == records)
        #expect(state.failureMessage == "Could not set capture to off. \(outcome) Disk full.")
    }
}
