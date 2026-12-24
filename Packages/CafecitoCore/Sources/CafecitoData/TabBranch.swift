import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class TabBranch {
    public private(set) var head: GitHead?
    private let directory: @Sendable (pid_t) -> URL?
    private let interval: Duration
    private let reader: any GitBranchReader
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(
        reader: any GitBranchReader = FileGitBranchReader(),
        directory: @escaping @Sendable (pid_t) -> URL? = { ProcessDirectory.current(ofProcess: $0) },
        interval: Duration = .seconds(2),
    ) {
        self.directory = directory
        self.interval = interval
        self.reader = reader
    }

    deinit {
        task?.cancel()
    }

    public func start(processID: @escaping @MainActor () -> pid_t) {
        guard task == nil else { return }
        task = Task { [weak self, interval] in
            while await self?.refresh(processID()) == true {
                do {
                    try await Task.sleep(for: interval)
                } catch {
                    return
                }
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
    }

    private func refresh(_ processID: pid_t) async -> Bool {
        let latest = await Self.read(processID, directory: directory, reader: reader)
        if latest != head {
            head = latest
        }
        return !Task.isCancelled
    }

    @concurrent
    private static func read(
        _ processID: pid_t,
        directory: @Sendable (pid_t) -> URL?,
        reader: any GitBranchReader,
    ) async -> GitHead? {
        directory(processID).flatMap { reader.head(forDirectory: $0) }
    }
}
