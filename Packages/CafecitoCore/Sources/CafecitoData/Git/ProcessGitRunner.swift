import CafecitoCore
import Darwin
import Foundation

public struct ProcessGitRunner: GitRunner {
    private let executable: URL
    private let timeout: Duration
    private let outputLimit: Int
    private let environmentOverrides: [String: String]

    public init(
        executable: URL = URL(filePath: "/usr/bin/git"),
        timeout: Duration = .seconds(10),
        outputLimit: Int = 16 * 1024 * 1024,
        environment: [String: String] = [:],
    ) {
        self.executable = executable
        self.timeout = timeout
        self.outputLimit = outputLimit
        environmentOverrides = environment
    }

    @concurrent
    public func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        let files = FileManager.default
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw .folderUnavailable(folder: folder.path)
        }
        guard files.isExecutableFile(atPath: executable.path) else { throw .gitNotInstalled }

        let directory = files.temporaryDirectory.appending(path: UUID().uuidString)
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch {
            throw .failed(status: -1, message: "Could not prepare Git output files. \(error.localizedDescription)")
        }
        defer { try? files.removeItem(at: directory) }

        let stdout = directory.appending(path: "stdout")
        let stderr = directory.appending(path: "stderr")
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.environment = environment()
        process.standardInput = FileHandle.nullDevice

        let timeoutError = GitError.timedOut(seconds: Int(timeout.components.seconds) + (timeout.components.attoseconds > 0 ? 1 : 0))
        do {
            try Data().write(to: stdout)
            try Data().write(to: stderr)
            let output = try FileHandle(forWritingTo: stdout)
            defer { try? output.close() }
            let errors = try FileHandle(forWritingTo: stderr)
            defer { try? errors.close() }
            process.standardOutput = output
            process.standardError = errors

            guard !Task.isCancelled else { throw GitError.cancelled }
            do {
                try process.run()
            } catch {
                guard files.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                    throw GitError.folderUnavailable(folder: folder.path)
                }
                throw GitError.failed(status: -1, message: "Git could not be started. \(error.localizedDescription)")
            }

            let deadline = ContinuousClock.now + timeout
            while process.isRunning {
                if Task.isCancelled { throw GitError.cancelled }
                if ContinuousClock.now >= deadline { throw timeoutError }
                try checkOutputSizes([stdout, stderr], files: files)
                do {
                    try await Task.sleep(for: .milliseconds(20))
                } catch {
                    throw GitError.cancelled
                }
            }

            guard !Task.isCancelled else { throw GitError.cancelled }
            try checkOutputSizes([stdout, stderr], files: files)
            // Preserve raw stdout for parsers that need byte-exact paths.
            let standardOutputData = try read(stdout)
            let standardOutput = String(decoding: standardOutputData, as: UTF8.self)
            let standardError = try String(decoding: read(stderr), as: UTF8.self)
            if process.terminationReason == .uncaughtSignal {
                throw GitError.failed(status: process.terminationStatus, message: "Git was terminated by signal \(process.terminationStatus).")
            }
            if process.terminationStatus != 0, standardError.contains("xcode-select") {
                throw GitError.gitNotInstalled
            }
            return GitOutput(
                status: process.terminationStatus,
                standardOutput: standardOutput,
                standardError: standardError,
                standardOutputData: standardOutputData,
            )
        } catch {
            if process.isRunning { await Self.stop(process) }
            throw (error as? GitError) ?? .failed(status: -1, message: error.localizedDescription)
        }
    }

    private static func stop(_ process: Process) async {
        process.terminate()
        // The grace period must also work when the caller has cancelled.
        await Task.detached { try? await Task.sleep(for: .milliseconds(100)) }.value
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        await Task.detached {
            for _ in 0 ..< 50 where process.isRunning {
                try? await Task.sleep(for: .milliseconds(20))
            }
        }.value
    }

    private func read(_ url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: min(outputLimit, Int.max - 1) + 1) ?? Data()
        if data.count > outputLimit { throw GitError.outputTooLarge(limit: outputLimit) }
        return data
    }

    /// The cap is approximate while git runs: it is polled every 20 ms, per stream.
    /// Stopping only signals git itself; children such as hooks or alias shells may outlive it.
    private func checkOutputSizes(_ urls: [URL], files: FileManager) throws {
        for url in urls {
            let attributes = try files.attributesOfItem(atPath: url.path)
            if let size = attributes[.size] as? NSNumber, size.int64Value > outputLimit {
                throw GitError.outputTooLarge(limit: outputLimit)
            }
        }
    }

    private func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        for name in ["GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY", "GIT_PREFIX",
                     "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS",
                     "GIT_EXTERNAL_DIFF", "GIT_CONFIG", "SSH_ASKPASS"]
        {
            environment[name] = nil
        }
        environment["LC_ALL"] = "C"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        // Disable optional locks so status never takes index.lock; writes still take required locks.
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        environment["GIT_PAGER"] = "cat"
        environment["PAGER"] = "cat"
        environment["GIT_EDITOR"] = "true"
        environment["GIT_SEQUENCE_EDITOR"] = "true"
        environment["GIT_ASKPASS"] = "true"
        environment["SSH_ASKPASS_REQUIRE"] = "never"
        return environment.merging(environmentOverrides) { _, override in override }
    }
}
