import CafecitoCore
import CafecitoData
import Foundation
import Testing

private struct ConflictRunner: GitRunner {
    let mode: String?
    let size: Int
    let oid = String(repeating: "a", count: 40)

    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        let command = Array(arguments.dropFirst(4))
        let output: String
        switch command {
        case ["rev-parse", "--show-toplevel"]: output = folder.path + "\n"
        case ["ls-files", "-u", "-z"]: output = mode.map { "\($0) \(oid) 2\tfile\0" } ?? ""
        case ["--no-replace-objects", "cat-file", "-s", oid]:
            #expect(mode != "160000")
            output = "\(size)\n"
        case ["--no-replace-objects", "cat-file", "blob", oid]:
            #expect(mode == "120000" && size <= 10)
            output = "target"
        case ["symbolic-ref", "--short", "-q", "HEAD"]: output = "main\n"
        case ["rev-parse", "-q", "--verify", "refs/stash"]:
            return GitOutput(status: 1, standardOutput: "", standardError: "")
        default:
            if command.starts(with: ["rev-parse", "--path-format=absolute"]) {
                output = (0 ..< 6).map { folder.path + "/missing-\($0)" }.joined(separator: "\n") + "\n"
            } else {
                Issue.record("Unexpected command: \(command)")
                throw .unexpectedOutput
            }
        }
        return GitOutput(status: 0, standardOutput: output, standardError: "")
    }
}

struct ConflictReaderTests {
    @Test func `skips oversized blobs and submodules and reads symlinks`() async throws {
        try await withTemporaryDirectory { folder in
            let oid = String(repeating: "a", count: 40)
            for (mode, size, expected) in [("100644", 20, ConflictContent.tooLarge(size: 20)),
                                           ("160000", 1, .submodule(objectID: oid)),
                                           ("120000", 6, .symlink(target: "target"))]
            {
                let reader = ConflictReader(git: GitService(runner: ConflictRunner(mode: mode, size: size)), versionLimit: 10)
                let result = try await reader.read(path: GitPath("file"), kind: .addedByUs, in: folder)
                #expect(result.ours.content == expected)
                #expect(result.base == .absent)
            }
            let reader = ConflictReader(git: GitService(runner: ConflictRunner(mode: nil, size: 0)))
            await #expect(throws: ConflictError.notConflicted(path: "file")) {
                try await reader.read(path: GitPath("file"), kind: .bothModified, in: folder)
            }
        }
    }
}
