import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@MainActor
@Suite("TabBranch", .timeLimit(.minutes(1)))
struct TabBranchTests {
    @Test func `follows the directory of the process`() async throws {
        var processID: pid_t = 1
        let branch = TabBranch(
            reader: FolderNameReader(),
            directory: { $0 > 0 ? URL(filePath: "/\($0)") : nil },
            interval: .milliseconds(5),
        )
        branch.start { processID }
        try await wait { branch.head == .branch("1") }

        processID = 2
        try await wait { branch.head == .branch("2") }

        processID = 0
        try await wait { branch.head == nil }
    }

    @Test func `stops once released`() async throws {
        let calls = CallLog()
        var branch: TabBranch? = TabBranch(interval: .milliseconds(5))
        weak var released = branch
        branch?.start {
            calls.record("processID")
            return 0
        }
        try await wait { !calls.calls.isEmpty }

        branch = nil
        try await wait { released == nil }
        let count = calls.calls.count
        try await Task.sleep(for: .milliseconds(40))

        #expect(calls.calls.count == count)
    }

    @Test func `reads the working directory of a running process`() {
        let directory = ProcessDirectory.current(ofProcess: getpid())

        #expect(directory?.resolvingSymlinksInPath() == URL.currentDirectory().resolvingSymlinksInPath())
        #expect(ProcessDirectory.current(ofProcess: 0) == nil)
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0 ..< 300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }
}

private struct FolderNameReader: GitBranchReader {
    func head(forDirectory directory: URL) -> GitHead? {
        .branch(directory.lastPathComponent)
    }
}
