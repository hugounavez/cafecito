import CafecitoCore
import CafecitoData
import Foundation
import Testing

private actor SerializationGitRunner: GitRunner {
    enum Event: Equatable, Sendable {
        case enter([String])
        case exit([String])
    }

    private(set) var events: [Event] = []
    private(set) var maxConcurrency = 0
    private var activeWrites = 0

    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        let command = Array(arguments.dropFirst(4))
        switch command {
        case ["rev-parse", "--show-toplevel"]:
            return GitOutput(status: 0, standardOutput: folder.path + "\n", standardError: "")
        case ["rev-parse", "--verify", "--quiet", "HEAD"]:
            return GitOutput(status: 0, standardOutput: "", standardError: "")
        default:
            events.append(.enter(command))
            activeWrites += 1
            maxConcurrency = max(maxConcurrency, activeWrites)
            try? await Task.sleep(for: .milliseconds(30))
            activeWrites -= 1
            events.append(.exit(command))
            return GitOutput(status: 0, standardOutput: "", standardError: "")
        }
    }
}

struct GitWriterSerializationTests {
    private func request(prefix: String) -> GitWriteRequest {
        let entries = (1 ... 201).map {
            StatusEntry(
                path: "\(prefix)-\($0)", originalPath: nil, index: .untracked, worktree: .untracked,
            )
        }
        let rows = ChangesModel(entries: entries).sections.flatMap(\.rows)
        return GitWriteRequest(action: .stage, rows: rows)
    }

    @Test func `same repository serializes whole requests`() async throws {
        let runner = SerializationGitRunner()
        let queue = RepositoryWriteQueue()
        let service = GitService(runner: runner)
        let folder = URL(filePath: "/repo")
        let requests = (1 ... 4).map { request(prefix: "request-\($0)") }

        let results = await withTaskGroup(of: GitWriteResult.self) { group in
            for request in requests {
                group.addTask {
                    await GitWriter(git: service, queue: queue).perform(request, folder: folder)
                }
            }
            var results: [GitWriteResult] = []
            for await result in group {
                results.append(result)
            }
            return results
        }

        #expect(results.count == requests.count)
        #expect(results.allSatisfy { $0.failure == nil })
        #expect(await runner.maxConcurrency == 1)

        let events = await runner.events
        let expectedPairs = requests.map { request in
            request.plan(hasHead: true).commands.flatMap {
                [SerializationGitRunner.Event.enter($0.arguments), .exit($0.arguments)]
            }
        }
        try checkRequestPairs(events, expectedPairs: expectedPairs)
    }

    private func checkRequestPairs(
        _ events: [SerializationGitRunner.Event],
        expectedPairs: [[SerializationGitRunner.Event]],
    ) throws {
        try #require(events.count == expectedPairs.count * 4)
        var remaining = expectedPairs
        for offset in stride(from: 0, to: events.count, by: 4) {
            let pair = Array(events[offset ..< (offset + 4)])
            let index = try #require(remaining.firstIndex(of: pair))
            remaining.remove(at: index)
        }
        #expect(remaining.isEmpty)
    }

    @Test func `invalid UTF 8 runs no write commands`() async throws {
        let runner = SerializationGitRunner()
        let validRequest = request(prefix: "valid")
        guard case let .rows(validRows) = validRequest.target else {
            Issue.record("Expected a row-based request")
            return
        }
        let invalidPath = GitPath(bytes: [0xFF])
        let invalidRows = ChangesModel(entries: [
            StatusEntry(gitPath: invalidPath, originalGitPath: nil, index: .untracked, worktree: .untracked),
        ]).sections.flatMap(\.rows)
        let request = GitWriteRequest(action: .stage, rows: validRows + invalidRows)
        let result = await GitWriter(git: GitService(runner: runner)).perform(
            request, folder: URL(filePath: "/repo"),
        )

        let failure = try #require(result.failure)
        #expect(failure.message == "Git cannot be given paths that are not valid UTF-8; nothing was changed.")
        #expect(failure.failedPaths == [invalidPath.display])
        #expect(await runner.events.isEmpty)
        #expect(await runner.maxConcurrency == 0)
    }

    @Test func `different repositories can overlap`() async {
        let runner = SerializationGitRunner()
        let writer = GitWriter(git: GitService(runner: runner), queue: RepositoryWriteQueue())
        let folders = [URL(filePath: "/repo"), URL(filePath: "/other-repo")]
        let results = await withTaskGroup(of: GitWriteResult.self) { group in
            for folder in folders {
                group.addTask {
                    await writer.perform(.all(.stage), folder: folder)
                }
            }
            var results: [GitWriteResult] = []
            for await result in group {
                results.append(result)
            }
            return results
        }

        #expect(results.count == 2)
        #expect(results.allSatisfy { $0.failure == nil })
        #expect(await runner.maxConcurrency == 2)
        #expect(await runner.events.count == 4)
    }
}
