import CafecitoCore
import Testing

@Suite("SelfTestResult")
struct SelfTestResultTests {
    @Test func `passing says what it does not prove`() {
        #expect(SelfTestResult.passed.isPassed)
        #expect(SelfTestResult.passed.message.contains("does not show that claude runs its hooks"))
    }

    @Test func `every failure explains itself`() {
        let failures: [SelfTestResult.Failure] = [
            .recorderMissing, .recorderNotExecutable, .couldNotPrepare("no space"), .couldNotStart("denied"),
            .exited(status: 1, message: "cannot write"), .exited(status: 2, message: ""), .timedOut,
            .noEventWritten, .unexpectedEvent,
        ]

        for failure in failures {
            let result = SelfTestResult.failed(failure)
            #expect(!result.isPassed)
            #expect(!result.message.isEmpty)
        }
        #expect(SelfTestResult.Failure.exited(status: 1, message: "cannot write").message.contains("cannot write"))
        #expect(SelfTestResult.Failure.exited(status: 2, message: "").message.contains("status 2"))
    }
}
