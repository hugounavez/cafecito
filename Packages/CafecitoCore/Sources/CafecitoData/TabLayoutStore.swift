import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class TabLayoutStore {
    public enum Loaded {
        case firstLaunch
        case restored(TabLayout, notices: [String])
        case damaged(reason: String)
    }

    public private(set) var failure: String?

    private let directory: URL
    private let debounce: Duration
    @ObservationIgnored private var written: TabLayout?
    @ObservationIgnored private var pending: TabLayout?
    @ObservationIgnored private var failed: TabLayout?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var writesBlocked = false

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

    public func load() -> Loaded {
        let file = directory.appending(path: "tabs.json")
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return .firstLaunch
        } catch {
            return quarantine(file, reason: error.localizedDescription)
        }
        switch TabLayoutRestore.restore(from: data) {
        case let .success(restored):
            return .restored(restored.layout, notices: restored.notices)
        case let .failure(error):
            return quarantine(file, reason: error.localizedDescription)
        }
    }

    private func quarantine(_ file: URL, reason: String) -> Loaded {
        let damaged = directory.appending(path: "tabs.json.damaged")
        let fileManager = FileManager.default
        do {
            var isDirectory: ObjCBool = false
            if fileManager.fileExists(atPath: damaged.path, isDirectory: &isDirectory) {
                guard !isDirectory.boolValue else { throw CocoaError(.fileWriteFileExists) }
                _ = try fileManager.replaceItemAt(damaged, withItemAt: file)
            } else {
                try fileManager.moveItem(at: file, to: damaged)
            }
            return .damaged(reason: "\(reason) Your saved tabs were kept as tabs.json.damaged.")
        } catch {
            writesBlocked = true
            debounceTask?.cancel()
            debounceTask = nil
            pending = nil
            failed = nil
            let message = "\(reason) The file could not be moved aside: \(error.localizedDescription). Saving tabs is disabled to preserve the original file."
            failure = message
            return .damaged(reason: message)
        }
    }

    public func save(_ layout: TabLayout) {
        guard !writesBlocked else { return }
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
        guard !writesBlocked else { return }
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
