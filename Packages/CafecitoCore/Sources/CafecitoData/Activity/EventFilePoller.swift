import CafecitoCore
import Foundation

public struct EventFilePoller: Sendable {
    private struct FileIdentity: Equatable {
        let created: Date?
        let identifier: UInt64?
    }

    private let codec: EventCodec
    private var identity: FileIdentity?
    private var offset: UInt64 = 0
    private var owesStartOver = false
    private var splitter = JSONLineSplitter()
    let url: URL

    public init(url: URL, codec: EventCodec = .standard) {
        self.codec = codec
        self.url = url
    }

    private func fileIdentity() throws -> FileIdentity? {
        do {
            var fresh = url
            fresh.removeAllCachedResourceValues()
            let values = try fresh.resourceValues(forKeys: [.creationDateKey, .fileIdentifierKey])
            return FileIdentity(created: values.creationDate, identifier: values.fileIdentifier)
        } catch let error as CocoaError where error.isMissingFile {
            return nil
        }
    }

    mutating func poll() throws -> EventBatch {
        var batch = try read()
        batch.startsOver = owesStartOver
        owesStartOver = false
        return batch
    }

    private mutating func read() throws -> EventBatch {
        guard let current = try fileIdentity() else {
            reset()
            return .empty
        }
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch let error as CocoaError where error.isMissingFile {
            reset()
            return .empty
        }
        defer { try? handle.close() }

        guard try fileIdentity() == current else {
            reset()
            return .empty
        }
        let size = try handle.seekToEnd()
        if current != identity || size < offset {
            reset()
            identity = current
        }
        try handle.seek(toOffset: offset)
        guard let data = try handle.readToEnd(), !data.isEmpty else { return .empty }
        offset += UInt64(data.count)
        return codec.decode(splitter.append(data))
    }

    private mutating func reset() {
        owesStartOver = owesStartOver || identity != nil
        identity = nil
        offset = 0
        splitter.reset()
    }
}

public extension EventFilePoller {
    func follow(
        pacer: PollPacer = PollPacer(),
        clock: some Clock<Duration> = ContinuousClock(),
    ) -> AsyncThrowingStream<EventBatch, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached {
                var poller = self
                do {
                    while true {
                        let batch = try poller.poll()
                        if batch != .empty {
                            continuation.yield(batch)
                        }
                        try await pacer.pause(on: clock)
                    }
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
