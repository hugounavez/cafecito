import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

private struct FixedTimeSource: TimeSource {
    let date: Date
    func now() -> Date { date }
}

@MainActor
@Suite("DataRetention")
struct DataRetentionTests {
    private let defaults = makeDefaults()
    private let later = FixedTimeSource(date: Date(timeIntervalSinceNow: 100 * 86_400))

    @Test func `nothing is deleted until a period is chosen`() async throws {
        try await withTemporaryDirectory { directory in
            let closed = try makeClosedTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)

            retention.deleteExpired()

            #expect(retention.period == .never)
            #expect(try names(in: directory) == closed)
        }
    }

    @Test func `an unrecognized stored period deletes nothing`() async throws {
        try await withTemporaryDirectory { directory in
            let closed = try makeClosedTab(in: directory)
            defaults.set("1h", forKey: "retentionPeriod")
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)

            retention.deleteExpired()

            #expect(retention.period == .never)
            #expect(try names(in: directory) == closed)
        }
    }

    @Test func `choosing a period deletes old closed tabs and is remembered`() async throws {
        try await withTemporaryDirectory { directory in
            _ = try makeClosedTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)

            retention.selectedPeriod = .thirtyDays

            #expect(try names(in: directory).isEmpty)
            #expect(retention.failure == nil)
            #expect(DataRetention(directory: directory, defaults: defaults).period == .thirtyDays)
        }
    }

    @Test func `a recent closed tab is kept`() async throws {
        try await withTemporaryDirectory { directory in
            let closed = try makeClosedTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults)

            retention.selectedPeriod = .oneDay

            #expect(try names(in: directory) == closed)
        }
    }

    @Test func `one recent file keeps the whole tab`() async throws {
        try await withTemporaryDirectory { directory in
            let closed = try makeClosedTab(in: directory)
            for name in closed where !name.hasSuffix(".jsonl") {
                try FileManager.default.setAttributes(
                    [.modificationDate: Date.distantPast],
                    ofItemAtPath: directory.appending(path: name).path,
                )
            }
            let retention = DataRetention(directory: directory, defaults: defaults)

            retention.selectedPeriod = .oneDay

            #expect(try names(in: directory) == closed)
        }
    }

    @Test func `a period changed elsewhere is read before deleting`() async throws {
        try await withTemporaryDirectory { directory in
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)
            retention.selectedPeriod = .oneDay
            DataRetention(directory: directory, defaults: defaults).selectedPeriod = .never
            let closed = try makeClosedTab(in: directory)

            retention.deleteExpired()

            #expect(try names(in: directory) == closed)
        }
    }

    @Test func `an open tab survives the schedule, also for another instance`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeOpenTab(in: directory)
            let before = try names(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)

            retention.selectedPeriod = .oneDay

            #expect(before.count == 2)
            #expect(try names(in: directory) == before)
            withExtendedLifetime(activity) {}
        }
    }

    @Test func `clear all keeps the lock of an open tab`() async throws {
        try await withTemporaryDirectory { directory in
            _ = try makeClosedTab(in: directory)
            let activity = makeOpenTab(in: directory)
            try appendRaw("line\n", to: activity.eventFile)
            try appendRaw("failure", to: activity.eventFile.deletingPathExtension().appendingPathExtension("failure"))
            let retention = DataRetention(directory: directory, defaults: defaults)

            retention.clearAll()

            let id = activity.id.uuidString
            #expect(try names(in: directory) == ["\(id).lock"])
            #expect(retention.failure == nil)
        }
    }

    @Test func `clear all removes the legacy capture file of a closed tab`() async throws {
        try await withTemporaryDirectory { directory in
            let closed = try makeClosedTab(in: directory)
            let tab = String(closed[0].prefix(36))
            try appendRaw("full", to: directory.appending(path: "\(tab).capture"))
            let retention = DataRetention(directory: directory, defaults: defaults)

            retention.clearAll()

            #expect(try names(in: directory).isEmpty)
        }
    }

    @Test func `a released tab counts as closed`() async throws {
        try await withTemporaryDirectory { directory in
            do {
                let lock = try TabLock.holding(directory.appending(path: TabFile(tab: UUID(), kind: .lock).name))
                withExtendedLifetime(lock) {}
            }
            let retention = DataRetention(directory: directory, defaults: defaults)

            retention.clearAll()

            #expect(try names(in: directory).isEmpty)
        }
    }

    @Test func `closing a tab keeps its data while retention is never`() async throws {
        try await withTemporaryDirectory { directory in
            let names = try makeClosedTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults)

            retention.deleteClosedTab(try #require(UUID(uuidString: String(names[0].prefix(36)))))

            #expect(try self.names(in: directory) == names)
        }
    }

    @Test func `closing a tab deletes only that tab once a period is chosen`() async throws {
        try await withTemporaryDirectory { directory in
            let closed = try makeClosedTab(in: directory)
            let other = try makeClosedTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults)
            retention.selectedPeriod = .oneWeek

            retention.deleteClosedTab(try #require(UUID(uuidString: String(closed[0].prefix(36)))))

            #expect(try names(in: directory) == other)
            #expect(retention.failure == nil)
        }
    }

    @Test func `a stopped tab can be deleted right away`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeOpenTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults)
            retention.selectedPeriod = .oneDay
            try appendRaw("failure", to: activity.eventFile.deletingPathExtension().appendingPathExtension("failure"))
            activity.stop()

            retention.deleteClosedTab(activity.id)

            let remaining = try names(in: directory)
            #expect(remaining.isEmpty)
        }
    }

    @Test func `a tab that is still open is not deleted`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = makeOpenTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults)
            retention.selectedPeriod = .oneDay

            retention.deleteClosedTab(activity.id)

            let remaining = try names(in: directory)
            #expect(remaining == ["\(activity.id).jsonl", "\(activity.id).lock"])
        }
    }

    @Test func `other files, folders and links are left alone`() async throws {
        try await withTemporaryDirectory { root in
            let directory = root.appending(path: "Events", directoryHint: .isDirectory)
            let outside = root.appending(path: "outside.jsonl")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try appendRaw("keep", to: outside)
            try appendRaw("keep", to: directory.appending(path: "notes.txt"))
            let folder = TabFile(tab: UUID(), kind: .events).name
            try FileManager.default.createDirectory(
                at: directory.appending(path: folder),
                withIntermediateDirectories: false,
            )
            try appendRaw("keep", to: directory.appending(path: "\(folder)/inside"))
            let link = TabFile(tab: UUID(), kind: .events).name
            try FileManager.default.createSymbolicLink(at: directory.appending(path: link), withDestinationURL: outside)
            let kept = try names(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)

            retention.clearAll()

            #expect(try names(in: directory) == kept)
            #expect(FileManager.default.fileExists(atPath: "\(directory.path)/\(folder)/inside"))
            #expect(try String(contentsOf: outside, encoding: .utf8) == "keep")
        }
    }

    @Test func `a linked events folder is refused`() async throws {
        try await withTemporaryDirectory { root in
            let target = root.appending(path: "target", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            let closed = try makeClosedTab(in: target)
            let link = root.appending(path: "Events", directoryHint: .isDirectory)
            try FileManager.default.createSymbolicLink(atPath: root.appending(path: "Events").path, withDestinationPath: target.path)
            let retention = DataRetention(directory: link, defaults: defaults)

            retention.clearAll()

            #expect(retention.failure?.hasPrefix("Could not delete data") == true)
            #expect(try names(in: target) == closed)
        }
    }

    @Test func `a linked lock prevents idle deletion and is reported`() async throws {
        try await withTemporaryDirectory { root in
            let directory = root.appending(path: "Events", directoryHint: .isDirectory)
            let tab = UUID()
            let files = ActivityFiles(directory: directory)
            try files.prepareEventFile(for: tab)
            try FileManager.default.createSymbolicLink(
                at: files.file(for: tab, kind: .lock),
                withDestinationURL: root.appending(path: "elsewhere"),
            )
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)

            retention.selectedPeriod = .oneDay
            #expect(try names(in: directory).count == 2)
            #expect(retention.failure?.contains(".lock") == true)

            retention.clearAll()
            #expect(try names(in: directory) == ["\(tab.uuidString).lock"])
        }
    }

    @Test func `a file that cannot be deleted is reported`() async throws {
        try await withTemporaryDirectory { directory in
            _ = try makeClosedTab(in: directory)
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            }
            let retention = DataRetention(directory: directory, defaults: defaults)

            retention.clearAll()

            #expect(retention.failure?.contains("Problems: 3. First: ") == true)
            #expect(retention.failure?.contains(".failure") == true)
            retention.dismissFailure()
            #expect(retention.failure == nil)
        }
    }

    @Test func `a missing events folder is not a failure`() async throws {
        try await withTemporaryDirectory { root in
            let retention = DataRetention(directory: root.appending(path: "Events"), defaults: defaults)

            retention.clearAll()

            #expect(retention.failure == nil)
        }
    }

    @Test func `the schedule deletes at the start and again after each interval`() async throws {
        try await withTemporaryDirectory { directory in
            _ = try makeClosedTab(in: directory)
            let retention = DataRetention(directory: directory, defaults: defaults, timeSource: later)
            defaults.set("1d", forKey: "retentionPeriod")

            retention.startSchedule(every: .milliseconds(10))
            try await waitUntilEmpty(directory)
            _ = try makeClosedTab(in: directory)
            try await waitUntilEmpty(directory)

            #expect(try names(in: directory).isEmpty)
        }
    }

    @Test func `a scheduled pass does not hide an earlier failure`() async throws {
        try await withTemporaryDirectory { directory in
            _ = try makeClosedTab(in: directory)
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            }
            defaults.set("1d", forKey: "retentionPeriod")
            let retention = DataRetention(directory: directory, defaults: defaults)
            retention.clearAll()

            retention.deleteExpired()

            #expect(retention.failure != nil)
        }
    }

    private func waitUntilEmpty(_ directory: URL) async throws {
        for _ in 0 ..< 500 {
            if try names(in: directory).isEmpty { return }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    private func makeClosedTab(in directory: URL) throws -> [String] {
        let tab = UUID().uuidString
        let names = ["\(tab).failure", "\(tab).jsonl", "\(tab).lock"]
        for name in names {
            try appendRaw("full", to: directory.appending(path: name))
        }
        return names
    }

    private func makeOpenTab(in directory: URL) -> TabActivity {
        let settings = CaptureSettings()
        return ActivityFiles(directory: directory).makeActivity(settings: settings)
    }

    private func names(in directory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }
}
