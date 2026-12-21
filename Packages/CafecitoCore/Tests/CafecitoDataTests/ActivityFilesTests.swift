@testable import CafecitoData
import Foundation
import Testing

@Suite("ActivityFiles")
struct ActivityFilesTests {
    @Test func `each tab gets its own file in the directory`() {
        let directory = URL(filePath: "/tmp/activity", directoryHint: .isDirectory)
        let files = ActivityFiles(directory: directory)
        let first = UUID()

        #expect(files.eventFile(for: first).path == "/tmp/activity/\(first.uuidString).jsonl")
        #expect(files.eventFile(for: first) != files.eventFile(for: UUID()))
    }

    @MainActor
    @Test func `made activity reports a preparation failure`() async throws {
        try await withTemporaryDirectory { root in
            let blocker = root.appending(path: "blocker", directoryHint: .notDirectory)
            try appendRaw("a file, not a folder", to: blocker)
            let files = ActivityFiles(directory: blocker.appending(path: "Events", directoryHint: .isDirectory))

            let activity = files.makeActivity(recorder: URL(filePath: "/tmp/recorder"), captureMode: .metadataOnly)

            #expect(activity.failure?.hasPrefix("Activity unavailable") == true)
        }
    }

    @MainActor
    @Test func `made activity watches the prepared file of its tab`() async throws {
        try await withTemporaryDirectory { directory in
            let files = ActivityFiles(directory: directory)
            let tab = UUID()

            let activity = files.makeActivity(
                for: tab,
                recorder: URL(filePath: "/tmp/the recorder"),
                captureMode: .full,
            )

            #expect(activity.id == tab)
            #expect(activity.eventFile == files.eventFile(for: tab))
            #expect(activity.failure == nil)
            #expect(activity.shellEnvironment == [
                "CAFECITO_EVENT_FILE=\(activity.eventFile.path)",
                "CAFECITO_RECORDER=/tmp/the recorder",
            ])
            #expect(FileManager.default.fileExists(atPath: activity.eventFile.path))
            let mode = try CaptureModeFiles().read(for: activity.eventFile)
            #expect(mode == .full)
        }
    }

    @MainActor
    @Test func `made activity reports a missing recorder`() async throws {
        try await withTemporaryDirectory { directory in
            let activity = ActivityFiles(directory: directory).makeActivity(recorder: nil, captureMode: .metadataOnly)

            #expect(activity.failure?.contains("recorder is missing") == true)
            #expect(activity.shellEnvironment == ["CAFECITO_EVENT_FILE=\(activity.eventFile.path)"])
        }
    }

    @MainActor
    @Test func `made activity reports a capture mode that cannot be written`() async throws {
        try await withTemporaryDirectory { directory in
            let files = ActivityFiles(
                directory: directory,
                captureModeFiles: CaptureModeFiles(fileManager: PermissionRefusingFileManager()),
            )
            let tab = UUID()

            let activity = files.makeActivity(
                for: tab,
                recorder: URL(filePath: "/tmp/recorder"),
                captureMode: .full,
            )

            #expect(activity.failure?.hasPrefix("Activity unavailable") == true)
            #expect(throws: (any Error).self) { try CaptureModeFiles().read(for: activity.eventFile) }
        }
    }

    @Test func `preparing again keeps what was written`() async throws {
        try await withTemporaryDirectory { directory in
            let files = ActivityFiles(directory: directory)
            let tab = UUID()
            try files.prepareEventFile(for: tab, captureMode: .full)
            try appendRaw("line\n", to: files.eventFile(for: tab))

            try files.prepareEventFile(for: tab, captureMode: .off)

            #expect(try CaptureModeFiles().read(for: files.eventFile(for: tab)) == .off)
            let text = try String(contentsOf: files.eventFile(for: tab), encoding: .utf8)
            #expect(text == "line\n")
        }
    }

    @Test func `preparing creates a private directory and file`() async throws {
        try await withTemporaryDirectory { root in
            let directory = root.appending(path: "Cafecito/Activity", directoryHint: .isDirectory)
            let files = ActivityFiles(directory: directory)
            let tab = UUID()

            try files.prepareEventFile(for: tab, captureMode: .metadataOnly)

            let folder = try FileManager.default.attributesOfItem(atPath: directory.path)
            let file = try FileManager.default.attributesOfItem(atPath: files.eventFile(for: tab).path)
            #expect(folder[.posixPermissions] as? Int == 0o700)
            #expect(file[.posixPermissions] as? Int == 0o600)
            #expect(file[.size] as? Int == 0)
        }
    }

    @Test func `preparing fails when the directory cannot be created`() async throws {
        try await withTemporaryDirectory { root in
            let blocker = root.appending(path: "blocker", directoryHint: .notDirectory)
            try appendRaw("a file, not a folder", to: blocker)
            let files = ActivityFiles(directory: blocker.appending(path: "Activity", directoryHint: .isDirectory))

            #expect(throws: (any Error).self) {
                try files.prepareEventFile(for: UUID(), captureMode: .metadataOnly)
            }
        }
    }

    @Test func `preparing makes an existing directory private`() async throws {
        try await withTemporaryDirectory { root in
            let directory = root.appending(path: "Events", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o755]
            )

            try ActivityFiles(directory: directory).prepareEventFile(for: UUID(), captureMode: .metadataOnly)

            let folder = try FileManager.default.attributesOfItem(atPath: directory.path)
            #expect(folder[.posixPermissions] as? Int == 0o700)
        }
    }

    @Test func `standard directory is inside Application Support`() {
        let path = ActivityFiles.standardDirectory.path
        #expect(path.hasSuffix("Library/Application Support/Cafecito/Events"))
    }
}
