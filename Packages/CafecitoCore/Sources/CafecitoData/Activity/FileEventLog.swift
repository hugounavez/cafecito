import CafecitoCore
import Foundation

public actor FileEventLog: EventLog {
    private let codec: EventCodec
    private let fileManager: FileManager
    private let onMalformedLines: @Sendable (Int) -> Void
    private let url: URL

    public init(
        url: URL,
        codec: EventCodec = .standard,
        fileManager: FileManager = .default,
        onMalformedLines: @escaping @Sendable (Int) -> Void = { _ in },
    ) {
        self.codec = codec
        self.fileManager = fileManager
        self.onMalformedLines = onMalformedLines
        self.url = url
    }

    public func append(_ event: ActivityEvent) throws {
        var line = try codec.line(for: event)
        try fileManager.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
        )
        if !fileManager.fileExists(atPath: url.path) {
            let created = fileManager.createFile(
                atPath: url.path,
                contents: nil,
                attributes: [.posixPermissions: 0o600],
            )
            guard created else { throw CocoaError(.fileWriteUnknown) }
        }
        let handle = try FileHandle(forUpdating: url)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        if size > 0 {
            try handle.seek(toOffset: size - 1)
            if try handle.read(upToCount: 1) != Data([0x0A]) {
                line.insert(0x0A, at: line.startIndex)
            }
        }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }

    public func events() throws -> [ActivityEvent] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.isMissingFile {
            return []
        }
        var splitter = JSONLineSplitter()
        let batch = codec.decode(splitter.append(data))
        if batch.malformedLineCount > 0 {
            onMalformedLines(batch.malformedLineCount)
        }
        return batch.events
    }
}

extension CocoaError {
    var isMissingFile: Bool {
        code == .fileReadNoSuchFile || code == .fileNoSuchFile
    }
}
