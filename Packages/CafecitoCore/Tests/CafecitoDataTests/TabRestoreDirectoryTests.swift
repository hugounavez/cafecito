import CafecitoData
import Foundation
import Testing

@MainActor
@Suite("TabRestoreDirectory")
struct TabRestoreDirectoryTests {
    @Test func `existing directory is used`() async throws {
        try await withTemporaryDirectory { directory in
            let result = TabRestoreDirectory.resolve(path: directory.path, tabName: "tab 2")
            #expect(result.directory.path == directory.path)
            #expect(result.notice == nil)
        }
    }

    @Test func `missing folder falls back to home and names the tab`() async throws {
        try await withTemporaryDirectory { directory in
            let missing = directory.appending(path: "missing")
            let result = TabRestoreDirectory.resolve(path: missing.path, tabName: "tab 2")
            #expect(result.directory == NewTabDirectory.home)
            #expect(result.notice?.contains(missing.path) == true)
            #expect(result.notice?.contains("tab 2") == true)
        }
    }

    @Test func `a file falls back to home`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "file")
            try Data().write(to: file)
            let result = TabRestoreDirectory.resolve(path: file.path, tabName: "tab 2")
            #expect(result.directory == NewTabDirectory.home)
            #expect(result.notice?.contains(file.path) == true)
        }
    }

    @Test func `nil path falls back to home without notice`() {
        let result = TabRestoreDirectory.resolve(path: nil, tabName: "tab 2")
        #expect(result.directory == NewTabDirectory.home)
        #expect(result.notice == nil)
    }
}
