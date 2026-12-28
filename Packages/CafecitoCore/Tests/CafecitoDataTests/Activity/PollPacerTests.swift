import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("PollCadence")
struct PollCadenceTests {
    @Test func `visible and hidden tabs get their own interval`() {
        let cadence = PollCadence(visible: .milliseconds(200), hidden: .seconds(2))
        #expect(cadence.interval(isVisible: true) == .milliseconds(200))
        #expect(cadence.interval(isVisible: false) == .seconds(2))
    }

    @Test func `a hidden tab never polls faster than a visible one`() {
        let cadence = PollCadence(visible: .seconds(1), hidden: .milliseconds(100))
        #expect(cadence.interval(isVisible: false) == .seconds(1))
    }

    @Test func `the standard cadence slows hidden tabs`() {
        #expect(PollCadence.standard.interval(isVisible: true) < PollCadence.standard.interval(isVisible: false))
    }
}

@Suite("PollPacer", .timeLimit(.minutes(1)))
struct PollPacerTests {
    private let cadence = PollCadence(visible: .milliseconds(200), hidden: .seconds(2))

    @Test func `a visible pacer sleeps for the visible interval`() async throws {
        let clock = ManualClock()
        let pacer = PollPacer(cadence: cadence, isVisible: true)
        let pause = Task { try await pacer.pause(on: clock) }
        try await waitForSleepers(clock)
        clock.advance(by: .milliseconds(200))
        try await pause.value
        #expect(clock.requestedSleeps == [.milliseconds(200)])
    }

    @Test func `a hidden pacer sleeps for the hidden interval`() async throws {
        let clock = ManualClock()
        let pacer = PollPacer(cadence: cadence, isVisible: false)
        let pause = Task { try await pacer.pause(on: clock) }
        try await waitForSleepers(clock)
        clock.advance(by: .milliseconds(200))
        #expect(clock.sleeperCount == 1)
        clock.advance(by: .milliseconds(1800))
        try await pause.value
        #expect(clock.requestedSleeps == [.seconds(2)])
    }

    @Test func `showing a hidden pacer ends the wait at once`() async throws {
        let clock = ManualClock()
        let pacer = PollPacer(cadence: cadence, isVisible: false)
        let pause = Task { try await pacer.pause(on: clock) }
        try await waitForSleepers(clock)
        pacer.setVisible(true)
        try await pause.value
        #expect(pacer.isVisible)
    }

    @Test func `a show that arrives between waits is not lost`() async throws {
        let clock = ManualClock()
        let pacer = PollPacer(cadence: cadence, isVisible: false)
        pacer.setVisible(true)
        try await pacer.pause(on: clock)
    }

    @Test func `hiding does not wake the wait`() async throws {
        let clock = ManualClock()
        let pacer = PollPacer(cadence: cadence, isVisible: true)
        let pause = Task { try await pacer.pause(on: clock) }
        try await waitForSleepers(clock)
        pacer.setVisible(false)
        #expect(clock.sleeperCount == 1)
        clock.advance(by: .milliseconds(200))
        try await pause.value
    }

    @Test func `cancelling the wait ends it`() async throws {
        let clock = ManualClock()
        let pacer = PollPacer(cadence: cadence, isVisible: false)
        let pause = Task { try await pacer.pause(on: clock) }
        try await waitForSleepers(clock)
        pause.cancel()
        await #expect(throws: CancellationError.self) { try await pause.value }
    }

    @Test func `a hidden tab still delivers events and a shown tab catches up at once`() async throws {
        try await withTemporaryDirectory { directory in
            let url = directory.appending(path: "tab.jsonl")
            let log = FileEventLog(url: url)
            let clock = ManualClock()
            let pacer = PollPacer(cadence: cadence, isVisible: false)
            try await log.append(makeEvent(.sessionStarted, at: 1))
            var iterator = EventFilePoller(url: url).follow(pacer: pacer, clock: clock).makeAsyncIterator()

            let first = try await iterator.next()
            #expect(first?.events == [makeEvent(.sessionStarted, at: 1)])
            try await waitForSleepers(clock)
            #expect(clock.requestedSleeps.last == .seconds(2))

            try await log.append(makeEvent(.toolStarted, at: 2))
            clock.advance(by: .seconds(2))
            let second = try await iterator.next()
            #expect(second?.events == [makeEvent(.toolStarted, at: 2)])

            try await waitForSleepers(clock)
            try await log.append(makeEvent(.toolFinished, at: 3))
            let sleepsBeforeShow = clock.requestedSleeps.count
            pacer.setVisible(true)
            let third = try await iterator.next()
            #expect(third?.events == [makeEvent(.toolFinished, at: 3)])
            try await waitForSleepers(clock)
            #expect(clock.requestedSleeps.count == sleepsBeforeShow + 1)
            #expect(clock.requestedSleeps.last == .milliseconds(200))
        }
    }

    private func waitForSleepers(_ clock: ManualClock) async throws {
        for _ in 0 ..< 500 where clock.sleeperCount == 0 {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(clock.sleeperCount > 0)
    }
}
