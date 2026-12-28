import CafecitoCore
@testable import CafecitoData
import Foundation

final class CallLog: @unchecked Sendable {
    var calls: [String] {
        lock.withLock { recorded }
    }

    private let lock = NSLock()
    private var recorded: [String] = []

    func record(_ name: String) {
        lock.withLock { recorded.append(name) }
    }
}

final class RecordingFileManager: FileManager {
    private let callLog: CallLog

    init(callLog: CallLog) {
        self.callLog = callLog
        super.init()
    }

    override func createDirectory(
        at url: URL,
        withIntermediateDirectories createIntermediates: Bool,
        attributes: [FileAttributeKey: Any]? = nil,
    ) throws {
        callLog.record("createDirectory")
        try super.createDirectory(at: url, withIntermediateDirectories: createIntermediates, attributes: attributes)
    }
}

func shippedPluginDirectory(from file: String = #filePath) throws -> URL {
    var directory = URL(filePath: file).deletingLastPathComponent()
    while true {
        let candidate = directory.appending(path: "integrations/claude-code", directoryHint: .isDirectory)
        if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        let parent = directory.deletingLastPathComponent()
        guard parent.path != directory.path else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "integrations/claude-code above \(file)"])
        }
        directory = parent
    }
}

func makeDefaults() -> UserDefaults {
    let name = "cafecito-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name) ?? .standard
    defaults.removePersistentDomain(forName: name)
    return defaults
}

func appendRaw(_ text: String, to url: URL) throws {
    if let handle = try? FileHandle(forWritingTo: url) {
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    } else {
        try Data(text.utf8).write(to: url)
    }
}

func makeEvent(_ kind: ActivityEvent.Kind, at seconds: TimeInterval = 0) -> ActivityEvent {
    ActivityEvent(timestamp: Date(timeIntervalSince1970: seconds), kind: kind)
}

func withTemporaryDirectory(_ body: (URL) async throws -> Void) async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("cafecito-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    try await body(directory)
}

extension PollPacer {
    static func fast() -> PollPacer {
        PollPacer(cadence: PollCadence(visible: .milliseconds(10), hidden: .milliseconds(10)))
    }
}
