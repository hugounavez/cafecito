import CafecitoCore
import Foundation

public struct ActivityFiles {
    public static let environmentKey = "CAFECITO_EVENT_FILE"
    static let recorderEnvironmentKey = "CAFECITO_RECORDER"

    public static var standardDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Cafecito/Events", directoryHint: .isDirectory)
    }

    private let captureModeFiles: CaptureModeFiles
    private let directory: URL
    private let fileManager: FileManager

    public init(
        directory: URL = ActivityFiles.standardDirectory,
        fileManager: FileManager = .default,
        captureModeFiles: CaptureModeFiles = CaptureModeFiles(),
    ) {
        self.captureModeFiles = captureModeFiles
        self.directory = directory
        self.fileManager = fileManager
    }

    func eventFile(for tab: UUID) -> URL {
        file(for: tab, kind: .events)
    }

    func file(for tab: UUID, kind: TabFile.Kind) -> URL {
        directory.appending(path: TabFile(tab: tab, kind: kind).name, directoryHint: .notDirectory)
    }

    @MainActor
    public func makeActivity(for tab: UUID = UUID(), recorder: URL?, settings: CaptureSettings) -> TabActivity {
        var failure: String?
        var lock: TabLock?
        do {
            try prepareDirectory()
            lock = try TabLock.holding(file(for: tab, kind: .lock))
            try createEventFile(for: tab)
        } catch {
            failure = "Activity unavailable: \(error.localizedDescription)"
        }
        let file = eventFile(for: tab)
        var environment = ["\(Self.environmentKey)=\(file.path)"]
        if let recorder {
            environment.append("\(Self.recorderEnvironmentKey)=\(recorder.path)")
        } else {
            failure = failure ?? "Activity unavailable: the recorder is missing from the app"
        }
        let activity = TabActivity(
            id: tab,
            poller: EventFilePoller(url: file),
            captureModeFiles: captureModeFiles,
            defaultCaptureMode: settings.defaultMode,
            failure: failure,
            lock: lock,
            recorder: recorder,
            shellEnvironment: environment,
        )
        activity.applyCaptureMode()
        settings.add(activity)
        activity.start()
        return activity
    }

    private func prepareDirectory() throws {
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700],
        )
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    }

    func prepareEventFile(for tab: UUID) throws {
        try prepareDirectory()
        try createEventFile(for: tab)
    }

    private func createEventFile(for tab: UUID) throws {
        let file = eventFile(for: tab)
        let path = file.path
        guard !fileManager.fileExists(atPath: path) else { return }
        let created = fileManager.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
        guard created else { throw CocoaError(.fileWriteUnknown) }
    }
}
