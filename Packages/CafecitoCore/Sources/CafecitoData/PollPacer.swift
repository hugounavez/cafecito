import CafecitoCore
import Foundation
import Synchronization

public final class PollPacer: Sendable {
    private struct State {
        var isVisible: Bool
        var isWakePending = false
        var waiter: CheckedContinuation<Void, Never>?
    }

    private let cadence: PollCadence
    private let state: Mutex<State>

    public init(cadence: PollCadence = .standard, isVisible: Bool = true) {
        self.cadence = cadence
        state = Mutex(State(isVisible: isVisible))
    }

    var isVisible: Bool {
        state.withLock { $0.isVisible }
    }

    public func setVisible(_ isVisible: Bool) {
        let waiter = state.withLock { state -> CheckedContinuation<Void, Never>? in
            let becameVisible = isVisible && !state.isVisible
            state.isVisible = isVisible
            guard becameVisible else { return nil }
            if let waiter = state.waiter {
                state.waiter = nil
                return waiter
            }
            state.isWakePending = true
            return nil
        }
        waiter?.resume()
    }

    func pause<C: Clock>(on clock: C) async throws where C.Duration == Duration {
        let interval = cadence.interval(isVisible: isVisible)
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await clock.sleep(for: interval) }
            group.addTask { await self.waitForWake() }
            _ = try await group.next()
            group.cancelAll()
        }
        try Task.checkCancellation()
    }

    private func waitForWake() async {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.isWakePending {
                        state.isWakePending = false
                        return true
                    }
                    if Task.isCancelled { return true }
                    state.waiter = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        } onCancel: {
            let waiter = state.withLock { state in
                defer { state.waiter = nil }
                return state.waiter
            }
            waiter?.resume()
        }
    }
}
