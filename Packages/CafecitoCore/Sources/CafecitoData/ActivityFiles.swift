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
        directory.appending(path: "\(tab.uuidString).jsonl", directoryHint: .notDirectory)
    }

    @MainActor
    public func makeActivity(for tab: UUID = UUID(), recorder: URL?, captureMode: CaptureMode) -> TabActivity {
        var failure: String?
        do {
            try prepareEventFile(for: tab, captureMode: captureMode)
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
            failure: failure,
            shellEnvironment: environment,
        )
        activity.start()
        return activity
    }

    func prepareEventFile(for tab: UUID, captureMode: CaptureMode) throws {
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700],
        )
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let file = eventFile(for: tab)
        try captureModeFiles.write(captureMode, for: file)
        let path = file.path
        guard !fileManager.fileExists(atPath: path) else { return }
        let created = fileManager.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
        guard created else { throw CocoaError(.fileWriteUnknown) }
    }
}
