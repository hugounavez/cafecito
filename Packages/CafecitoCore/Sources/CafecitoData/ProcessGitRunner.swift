import CafecitoCore
import Darwin
import Foundation

public struct ProcessGitRunner: GitRunner {
    private let executable: URL
    private let timeout: Duration

    public init(executable: URL = URL(filePath: "/usr/bin/git"), timeout: Duration = .seconds(10)) {
        self.executable = executable
        self.timeout = timeout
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
        process.environment = Self.environment()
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
                do {
                    try await Task.sleep(for: .milliseconds(20))
                } catch {
                    throw GitError.cancelled
                }
            }

            guard !Task.isCancelled else { throw GitError.cancelled }
            let standardOutput = String(decoding: try Data(contentsOf: stdout), as: UTF8.self)
            let standardError = String(decoding: try Data(contentsOf: stderr), as: UTF8.self)
            if process.terminationStatus != 0, standardError.contains("xcode-select") {
                throw GitError.gitNotInstalled
            }
            return GitOutput(
                status: process.terminationStatus,
                standardOutput: standardOutput,
                standardError: standardError,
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

    private static func environment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        for name in ["GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY"] {
            environment[name] = nil
        }
        environment["LC_ALL"] = "C"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        return environment
    }
}
