import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("CaptureModeFiles")
struct CaptureModeFilesTests {
    @Test func `sits next to the event file of its tab`() async throws {
        try await withTemporaryDirectory { directory in
            try CaptureModeFiles().write(.off, for: directory.appending(path: "tab.jsonl"))

            let text = try String(contentsOf: directory.appending(path: "tab.capture"), encoding: .utf8)
            #expect(text == "off")
        }
    }

    @Test(arguments: [CaptureMode.full, .metadataOnly, .off])
    func `reads back what was written in a private file`(mode: CaptureMode) async throws {
        try await withTemporaryDirectory { directory in
            let files = CaptureModeFiles()
            let eventFile = directory.appending(path: "tab.jsonl")
            try files.write(.full, for: eventFile)

            try files.write(mode, for: eventFile)

            #expect(try files.read(for: eventFile) == mode)
            let path = directory.appending(path: "tab.capture").path
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            #expect(attributes[.posixPermissions] as? Int == 0o600)
        }
    }

    @Test func `writing restores a missing private directory`() async throws {
        try await withTemporaryDirectory { root in
            let directory = root.appending(path: "Events", directoryHint: .isDirectory)

            try CaptureModeFiles().write(.off, for: directory.appending(path: "tab.jsonl"))

            let attributes = try FileManager.default.attributesOfItem(atPath: directory.path)
            #expect(attributes[.posixPermissions] as? Int == 0o700)
        }
    }

    @Test func `a missing file cannot be read`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "tab.jsonl")

            #expect(throws: (any Error).self) { try CaptureModeFiles().read(for: eventFile) }
        }
    }

    @Test(arguments: ["", "FULL", "full\n", "everything"])
    func `unrecognized content cannot be read`(content: String) async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "tab.jsonl")
            try Data(content.utf8).write(to: directory.appending(path: "tab.capture"))

            #expect(throws: (any Error).self) { try CaptureModeFiles().read(for: eventFile) }
        }
    }

    @Test func `a failed write leaves no earlier mode behind`() async throws {
        try await withTemporaryDirectory { directory in
            let eventFile = directory.appending(path: "tab.jsonl")
            try CaptureModeFiles().write(.full, for: eventFile)
            let refused = CaptureModeFiles(fileManager: PermissionRefusingFileManager())

            #expect(throws: (any Error).self) { try refused.write(.off, for: eventFile) }

            #expect(!FileManager.default.fileExists(atPath: directory.appending(path: "tab.capture").path))
        }
    }
}
