import CafecitoCore
import Foundation

public struct RecorderSelfTest: Sendable {
    private static let sessionID = "cafecito-self-test"
    private static let messageLimit = 300

    private let timeout: Duration
    private let temporaryDirectory: URL

    public init(timeout: Duration = .seconds(5), temporaryDirectory: URL = FileManager.default.temporaryDirectory) {
        self.timeout = timeout
        self.temporaryDirectory = temporaryDirectory
    }

    public func run(script: URL?, path: String) async -> SelfTestResult {
        await Self.perform(script: script, path: path, timeout: timeout, in: temporaryDirectory)
    }

    @concurrent
    private static func perform(script: URL?, path: String, timeout: Duration, in temporaryDirectory: URL) async -> SelfTestResult {
        let fileManager = FileManager()
        var isDirectory: ObjCBool = false
        guard let script, fileManager.fileExists(atPath: script.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            return .failed(.scriptMissing)
        }
        guard let python = PythonLocator().executable(path: path) else { return .failed(.pythonMissing) }
        let directory = temporaryDirectory.appending(path: "cafecito-self-test-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: directory) }
        let eventFile = directory.appending(path: "events.jsonl", directoryHint: .notDirectory)
        let errorFile = directory.appending(path: "recorder.err", directoryHint: .notDirectory)
        let input = directory.appending(path: "payload.json", directoryHint: .notDirectory)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard fileManager.createFile(atPath: eventFile.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                throw CocoaError(.fileWriteUnknown)
            }
            try Data(#"{"session_id":"\#(sessionID)"}"#.utf8).write(to: input)
            _ = fileManager.createFile(atPath: errorFile.path, contents: nil, attributes: [.posixPermissions: 0o600])
        } catch {
            return .failed(.couldNotPrepare(error.localizedDescription))
        }
        let process = Process()
        process.executableURL = python
        process.arguments = ["-I", script.path, "session_started"]
        process.environment = [ActivityFiles.environmentKey: eventFile.path, "PATH": path, "HOME": NSHomeDirectory()]
        var handles: [FileHandle] = []
        defer { handles.forEach { try? $0.close() } }
        do {
            let standardInput = try FileHandle(forReadingFrom: input)
            handles.append(standardInput)
            let standardError = try FileHandle(forWritingTo: errorFile)
            handles.append(standardError)
            process.standardInput = standardInput
            process.standardOutput = FileHandle.nullDevice
            process.standardError = standardError
            try process.run()
        } catch {
            return .failed(.couldNotStart(error.localizedDescription))
        }
        let deadline = ContinuousClock.now + timeout
        while process.isRunning {
            if ContinuousClock.now >= deadline {
                process.terminate()
                process.waitUntilExit()
                return .failed(.timedOut)
            }
            do {
                try await Task.sleep(for: .milliseconds(10))
            } catch {
                process.terminate()
                process.waitUntilExit()
                return .failed(.timedOut)
            }
        }
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            return .failed(.exited(status: process.terminationStatus, message: message(in: errorFile)))
        }
        return verify(eventFile)
    }

    private static func message(in file: URL) -> String {
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        return String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(messageLimit))
    }

    private static func verify(_ eventFile: URL) -> SelfTestResult {
        guard let data = try? Data(contentsOf: eventFile), !data.isEmpty else {
            return .failed(.noEventWritten)
        }
        var splitter = JSONLineSplitter()
        let events = EventCodec.standard.decode(splitter.append(data)).events
        guard let event = events.first else { return .failed(.noEventWritten) }
        guard events.count == 1, event.kind == .sessionStarted, event.sessionID == sessionID else {
            return .failed(.unexpectedEvent)
        }
        return .passed
    }
}
