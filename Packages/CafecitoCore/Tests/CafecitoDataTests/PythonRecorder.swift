import Foundation
import Testing

enum PythonRecorder {
    private struct RecorderError: Error, CustomStringConvertible {
        let description: String
    }

    struct RecorderRun {
        let status: Int32
        let stderr: String

        func expectSuccess() {
            #expect(status == 0, "Recorder stderr: \(stderr)")
            #expect(stderr.isEmpty)
        }
    }

    static func script() throws -> URL {
        var directory = URL(filePath: #filePath).deletingLastPathComponent()
        while true {
            let candidate = directory.appending(path: "integrations/claude-code/hooks/record.py")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            let parent = directory.deletingLastPathComponent()
            guard parent.path != directory.path else {
                throw RecorderError(description: "Could not find integrations/claude-code/hooks/record.py above \(#filePath)")
            }
            directory = parent
        }
    }

    private static func python() throws -> URL {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let candidates = ["/usr/bin/python3"] + path.split(separator: ":", omittingEmptySubsequences: false).map {
            URL(filePath: $0.isEmpty ? "." : String($0)).appending(path: "python3").path
        }
        guard let executable = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw RecorderError(description: "python3 is required for recorder tests but was not found at /usr/bin/python3 or on PATH")
        }
        return URL(filePath: executable)
    }

    static func run(
        _ kind: String,
        payload: String,
        eventFile: URL,
        setEventFile: Bool = true,
    ) throws -> RecorderRun {
        let process = Process()
        process.executableURL = try Self.python()
        process.arguments = ["-I", try Self.script().path, kind]
        var environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("PYTHON") }
        environment["CAFECITO_EVENT_FILE"] = setEventFile ? eventFile.path : nil
        process.environment = environment
        let input = Pipe()
        let errors = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        try process.run()
        let deadline = DispatchTime.now() + 10
        try input.fileHandleForWriting.write(contentsOf: Data(payload.utf8))
        try input.fileHandleForWriting.close()
        guard finished.wait(timeout: deadline) == .success else {
            process.terminate()
            process.waitUntilExit()
            throw RecorderError(description: "Python recorder timed out after 10 seconds for \(kind)")
        }
        let stderr = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return RecorderRun(status: process.terminationStatus, stderr: stderr)
    }
}
