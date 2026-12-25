import Darwin
import Foundation

public struct LoginShellPath: Sendable {
    private let runner: @Sendable (String) async -> String?

    public init(runner: @escaping @Sendable (String) async -> String? = LoginShellPath.run) {
        self.runner = runner
    }

    public func path(shell: String) async -> String? {
        await runner(shell)
    }

    public static var fallback: String {
        let environmentPath = ProcessInfo.processInfo.environment["PATH"] ?? ""
        return environmentPath.isEmpty ? "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin" : environmentPath
    }

    public func path(shell: String, fallback: String) async -> String {
        await path(shell: shell) ?? fallback
    }

    static func extractPath(from output: String) -> String? {
        let marker = "<<CAFECITO_PATH>>"
        guard let start = output.range(of: marker),
              let end = output.range(of: marker, range: start.upperBound ..< output.endIndex)
        else { return nil }
        return String(output[start.upperBound ..< end.lowerBound])
    }

    static func extractPath(from data: Data) -> String? {
        extractPath(from: String(decoding: data, as: UTF8.self))
    }

    @concurrent
    public static func run(shell: String) async -> String? {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        guard FileManager.default.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let output = try? FileHandle(forWritingTo: file)
        else { return nil }
        defer { try? output.close() }

        let process = Process()
        process.executableURL = URL(filePath: shell)
        process.arguments = ["-l", "-i", "-c", "printf '<<CAFECITO_PATH>>%s<<CAFECITO_PATH>>' \"$PATH\""]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let deadline = ContinuousClock.now + .seconds(3)
            while process.isRunning {
                if ContinuousClock.now >= deadline || Task.isCancelled {
                    await stop(process)
                    return nil
                }
                try await Task.sleep(for: .milliseconds(20))
            }
            guard process.terminationReason == .exit, process.terminationStatus == 0 else { return nil }
            return extractPath(from: try Data(contentsOf: file))
        } catch {
            if process.isRunning { await stop(process) }
            return nil
        }
    }

    private static func stop(_ process: Process) async {
        process.terminate()
        // Allow the shell to exit even if the calling task was cancelled.
        await Task.detached { try? await Task.sleep(for: .milliseconds(500)) }.value
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }
}
