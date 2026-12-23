import CafecitoCore
import Foundation

public struct GitService: Sendable {
    private let runner: any GitRunner

    public init(runner: any GitRunner) {
        self.runner = runner
    }

    public func run(
        _ arguments: [String],
        in folder: URL,
        allowedStatuses: Set<Int32> = [0],
    ) async throws(GitError) -> GitOutput {
        // User config must not change parsed output. Leave core.quotepath alone:
        // parsers use NUL-delimited (-z) output or handle quoted paths themselves.
        let output = try await runner.run(["--no-pager", "--no-optional-locks", "-c", "color.ui=false"] + arguments, in: folder)
        guard allowedStatuses.contains(output.status) else {
            if output.status == 128, output.standardError.contains("not a git repository") {
                throw .notARepository(folder: folder.path)
            }
            throw .failed(status: output.status, message: output.standardError)
        }
        return output
    }

    func repositoryTop(of folder: URL) async throws(GitError) -> URL {
        let location = try await run(["rev-parse", "--show-toplevel"], in: folder)
        var path = location.standardOutput
        if path.hasSuffix("\n") { path.removeLast() }
        guard path.hasPrefix("/") else { throw GitError.unexpectedOutput }
        return URL(filePath: path, directoryHint: .isDirectory)
    }
}
