import Foundation

public struct ActivityFiles {
    public static let environmentKey = "CAFECITO_EVENT_FILE"

    public static var standardDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Cafecito/Events", directoryHint: .isDirectory)
    }

    private let directory: URL
    private let fileManager: FileManager

    public init(directory: URL = ActivityFiles.standardDirectory, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    func eventFile(for tab: UUID) -> URL {
        directory.appending(path: "\(tab.uuidString).jsonl", directoryHint: .notDirectory)
    }

    @MainActor
    public func makeActivity(for tab: UUID = UUID()) -> TabActivity {
        var failure: String?
        do {
            try prepareEventFile(for: tab)
        } catch {
            failure = "Activity unavailable: \(error.localizedDescription)"
        }
        let activity = TabActivity(id: tab, poller: EventFilePoller(url: eventFile(for: tab)), failure: failure)
        activity.start()
        return activity
    }

    func prepareEventFile(for tab: UUID) throws {
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700],
        )
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let path = eventFile(for: tab).path
        guard !fileManager.fileExists(atPath: path) else { return }
        let created = fileManager.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
        guard created else { throw CocoaError(.fileWriteUnknown) }
    }
}
