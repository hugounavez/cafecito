import CafecitoCore
@testable import CafecitoData
import Foundation
import Observation
import Testing

@MainActor
@Suite("CaptureSettings", .timeLimit(.minutes(1)))
struct CaptureSettingsTests {
    @Test func `starts at metadata only`() {
        #expect(CaptureSettings(defaults: makeDefaults()).defaultMode == .metadataOnly)
    }

    @Test(arguments: CaptureMode.allCases)
    func `keeps the default mode for the next launch`(mode: CaptureMode) {
        let defaults = makeDefaults()

        CaptureSettings(defaults: defaults).defaultMode = mode

        #expect(CaptureSettings(defaults: defaults).defaultMode == mode)
    }

    @Test func `turns capture off when the stored value is unreadable`() {
        let defaults = makeDefaults()
        defaults.set("everything", forKey: "captureMode")
        #expect(CaptureSettings(defaults: defaults).defaultMode == .off)

        defaults.set(["full"], forKey: "captureMode")
        #expect(CaptureSettings(defaults: defaults).defaultMode == .off)
    }

    @Test func `a new default reaches open tabs`() async throws {
        try await withTemporaryDirectory { directory in
            let settings = CaptureSettings(defaults: makeDefaults())
            let files = ActivityFiles(directory: directory)
            let first = files.makeActivity(settings: settings)
            let second = files.makeActivity(settings: settings)

            settings.defaultMode = .off

            for activity in [first, second] {
                let written = try CaptureModeFiles().read(for: activity.eventFile)
                #expect(written == .off)
                #expect(activity.captureState == .applied(.off))
                #expect(activity.defaultCaptureMode == .off)
            }
        }
    }

    @Test func `does not keep closed tabs alive`() async throws {
        try await withTemporaryDirectory { directory in
            let settings = CaptureSettings(defaults: makeDefaults())
            var activity: TabActivity? = ActivityFiles(directory: directory)
                .makeActivity(settings: settings)
            weak let released = activity

            activity = nil
            for _ in 0 ..< 300 where released != nil {
                try await Task.sleep(for: .milliseconds(10))
            }

            #expect(released == nil)
        }
    }

    @Test func `tells observers when a closed tab leaves`() async throws {
        try await withTemporaryDirectory { directory in
            let settings = CaptureSettings(defaults: makeDefaults())
            var activity: TabActivity? = ActivityFiles(directory: directory)
                .makeActivity(settings: settings)
            #expect(activity != nil)
            let changes = CallLog()
            withObservationTracking {
                _ = settings.failures
            } onChange: {
                changes.record("changed")
            }

            activity = nil
            for _ in 0 ..< 300 where changes.calls.isEmpty {
                try await Task.sleep(for: .milliseconds(10))
            }

            #expect(changes.calls == ["changed"])
        }
    }

    @Test func `a failed change that cannot remove the old mode says it is still in effect`() async throws {
        try await withTemporaryDirectory { directory in
            let fileManager = SwitchableFileManager()
            let settings = CaptureSettings(defaults: makeDefaults())
            settings.defaultMode = .full
            let activity = TabActivity(
                id: UUID(),
                poller: EventFilePoller(url: directory.appending(path: "tab.jsonl")),
                captureModeFiles: CaptureModeFiles(fileManager: fileManager),
                defaultCaptureMode: .full,
                shellEnvironment: [],
            )
            activity.applyCaptureMode()
            settings.add(activity)
            try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
            fileManager.refusesRemoval = true

            settings.defaultMode = .off

            #expect(activity.captureState.inEffect == .full)
            #expect(settings.failures.first?.message.contains("still capturing in full") == true)
        }
    }

    @Test func `retrying a failed change applies it`() async throws {
        try await withTemporaryDirectory { directory in
            let fileManager = SwitchableFileManager()
            let activity = TabActivity(
                id: UUID(),
                poller: EventFilePoller(url: directory.appending(path: "tab.jsonl")),
                captureModeFiles: CaptureModeFiles(fileManager: fileManager),
                defaultCaptureMode: .metadataOnly,
                shellEnvironment: [],
            )
            activity.applyCaptureMode()
            fileManager.refusesPermissions = true
            activity.setDefaultCaptureMode(.full)
            #expect(activity.captureState.failureMessage != nil)
            #expect(activity.captureState.inEffect == nil)

            fileManager.refusesPermissions = false
            activity.retryCaptureMode()

            #expect(activity.captureState == .applied(.full))
            let written = try CaptureModeFiles().read(for: activity.eventFile)
            #expect(written == .full)
        }
    }
}
