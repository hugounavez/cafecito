@testable import CafecitoData
import Foundation
import Testing

@Suite("EventFileWriter")
struct EventFileWriterTests {
    @Test func `creates a private file and appends to it`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab.jsonl", directoryHint: .notDirectory)
            let writer = EventFileWriter(path: file.path)

            try writer.append(Data("one\n".utf8))
            try writer.append(Data("two\n".utf8))

            #expect(try String(contentsOf: file, encoding: .utf8) == "one\ntwo\n")
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect(attributes[.posixPermissions] as? Int == 0o600)
        }
    }

    @Test func `throws when the folder is missing`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "missing/tab.jsonl", directoryHint: .notDirectory)

            #expect(throws: (any Error).self) {
                try EventFileWriter(path: file.path).append(Data("one\n".utf8))
            }
        }
    }
}
