@testable import CafecitoData
import Foundation
import Testing

@Suite("NewTabDirectory")
struct NewTabDirectoryTests {
    private let home = URL(filePath: "/home-stand-in", directoryHint: .isDirectory)

    @Test func `an existing folder is used as it is`() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let result = NewTabDirectory.inCurrentFolder(of: folder, home: home)

        #expect(result.directory == folder)
        #expect(result.failure == nil)
    }

    @Test func `an unknown folder falls back to home with a failure`() {
        let result = NewTabDirectory.inCurrentFolder(of: nil, home: home)

        #expect(result.directory == home)
        #expect(result.failure == .unavailable)
    }

    @Test func `a deleted folder falls back to home and names the path`() {
        let gone = URL(filePath: "/definitely/not/here", directoryHint: .isDirectory)

        let result = NewTabDirectory.inCurrentFolder(of: gone, home: home)

        #expect(result.directory == home)
        #expect(result.failure == .missing("/definitely/not/here"))
        #expect(result.failure?.errorDescription?.contains("/definitely/not/here") == true)
    }

    @Test func `a file is not accepted as a folder`() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let result = NewTabDirectory.inCurrentFolder(of: file, home: home)

        #expect(result.directory == home)
        #expect(result.failure == .missing(file.path))
    }

    @Test func `a folder without access falls back to home and says it cannot be opened`() throws {
        try #require(getuid() != 0, "root can open any folder")
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: folder.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: folder)
        }

        let result = NewTabDirectory.inCurrentFolder(of: folder, home: home)

        #expect(result.directory == home)
        #expect(result.failure == .inaccessible(folder.path))
        #expect(result.failure?.errorDescription?.contains("can no longer be opened") == true)
    }
}
