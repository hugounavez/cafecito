import Foundation
import System

package struct EventFileWriter {
    private let path: FilePath

    package init(path: String) {
        self.path = FilePath(path)
    }

    package func append(_ line: Data) throws {
        let file = try FileDescriptor.open(
            path,
            .writeOnly,
            options: [.append, .create],
            permissions: .ownerReadWrite,
        )
        try file.closeAfter {
            let written = try line.withUnsafeBytes { try file.write($0) }
            guard written == line.count else { throw CocoaError(.fileWriteUnknown) }
        }
    }
}
