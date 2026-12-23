import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class DataRetention {
    private static let defaultsKey = "retentionPeriod"

    public private(set) var failure: String?
    public private(set) var period = RetentionPeriod.never

    @ObservationIgnored private let defaults: UserDefaults
    private let directory: EventDirectory
    @ObservationIgnored private var schedule: Task<Void, Never>?
    private let timeSource: any TimeSource

    public init(
        directory: URL = ActivityFiles.standardDirectory,
        defaults: UserDefaults = .standard,
        fileManager: FileManager = .default,
        timeSource: any TimeSource = SystemTimeSource(),
    ) {
        self.defaults = defaults
        self.directory = EventDirectory(url: directory, fileManager: fileManager)
        self.timeSource = timeSource
        reload()
    }

    deinit {
        schedule?.cancel()
    }

    public var selectedPeriod: RetentionPeriod {
        get { period }
        set {
            defaults.set(newValue.rawValue, forKey: Self.defaultsKey)
            period = newValue
            failure = nil
            deleteExpired()
        }
    }

    public func clearAll() {
        failure = nil
        delete(.everything)
    }

    public func deleteClosedTab(_ tab: UUID) {
        guard period != .never else { return }
        delete(.closedTab, onlyTab: tab)
    }

    func deleteExpired() {
        reload()
        guard let age = period.maximumAge else { return }
        delete(.idle(atLeast: age))
    }

    public func dismissFailure() {
        failure = nil
    }

    public func reload() {
        let stored = RetentionPeriod(rawValue: defaults.string(forKey: Self.defaultsKey) ?? "") ?? .never
        if stored != period {
            period = stored
        }
    }

    public func startSchedule(every interval: Duration = .seconds(3600)) {
        guard schedule == nil else { return }
        schedule = Task { [weak self] in
            while !Task.isCancelled {
                self?.deleteExpired()
                try? await Task.sleep(for: interval)
            }
        }
    }

    private func delete(_ rule: DeletionRule, onlyTab tab: UUID? = nil) {
        do {
            let failures = try directory.delete(rule, onlyTab: tab, now: timeSource.now())
            if let first = failures.first {
                failure = "Could not delete all data. Problems: \(failures.count). First: \(first)"
            }
        } catch {
            failure = "Could not delete data. \(error.localizedDescription)"
        }
    }
}
