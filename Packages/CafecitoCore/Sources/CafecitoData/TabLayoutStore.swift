import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class TabLayoutStore {
    public private(set) var failure: String?

    private let directory: URL
    private let debounce: Duration
    @ObservationIgnored private var written: TabLayout?
    @ObservationIgnored private var pending: TabLayout?
    @ObservationIgnored private var failed: TabLayout?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?

    public init(
        directory: URL = URL.applicationSupportDirectory.appending(path: "Cafecito", directoryHint: .isDirectory),
        debounce: Duration = .milliseconds(500),
    ) {
        self.directory = directory
        self.debounce = debounce
    }

    deinit {
        debounceTask?.cancel()
    }

    public func save(_ layout: TabLayout) {
        guard layout != (pending ?? failed ?? written) else { return }
        pending = layout
        debounceTask?.cancel()
        debounceTask = Task { [weak self, debounce] in
            do {
                try await Task.sleep(for: debounce)
            } catch {
                return
            }
            self?.flushNow()
        }
    }

    public func dismissFailure() {
        failure = nil
    }

    public func flushNow() {
        debounceTask?.cancel()
        debounceTask = nil
        guard let layout = pending ?? failed else { return }
        pending = nil
        do {
            try Self.write(layout, directory: directory)
            written = layout
            failed = nil
            failure = nil
        } catch {
            failed = layout
            failure = "Could not save your tabs: \(error.localizedDescription)"
        }
    }

    private static func write(_ layout: TabLayout, directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(layout)
        try data.write(to: directory.appending(path: "tabs.json"), options: .atomic)
    }
}
