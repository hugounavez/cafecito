import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

private final class FakeFleetRunner: GitRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var active = 0
    private var peak = 0
    private var statusFolders: [String] = []
    private var cancelled = 0
    private let listing: String
    private let delay: Duration
    private let failing: Set<String>
    private let hanging: Set<String>

    var maxConcurrent: Int { lock.withLock { peak } }
    var statusCalls: [String] { lock.withLock { statusFolders } }
    var cancelledCalls: Int { lock.withLock { cancelled } }
    var activeCalls: Int { lock.withLock { active } }

    init(listing: String, delay: Duration = .milliseconds(0), failing: Set<String> = [], hanging: Set<String> = []) {
        self.listing = listing
        self.delay = delay
        self.failing = failing
        self.hanging = hanging
    }

    func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
        if arguments.first == "worktree" { return output(listing) }
        lock.withLock {
            active += 1
            peak = max(peak, active)
            if arguments.contains("status") { statusFolders.append(folder.path) }
        }
        defer { lock.withLock { active -= 1 } }
        do {
            if hanging.contains(folder.path) { try await Task.sleep(for: .seconds(60)) }
            try await Task.sleep(for: delay)
        } catch {
            lock.withLock { cancelled += 1 }
            throw .cancelled
        }
        if failing.contains(folder.path) { throw .failed(status: 128, message: "fatal: broken") }
        if arguments.contains("status") { return output("## main...origin/main [ahead 1]\0 M file\0") }
        return output("abc1234\u{1f}Fix it\u{1f}1700000000\n")
    }

    private func output(_ text: String) -> GitOutput {
        GitOutput(status: 0, standardOutput: text, standardError: "")
    }
}

private func porcelain(_ paths: [String], bare: Set<String> = []) -> String {
    paths.map { path in
        bare.contains(path)
            ? "worktree \(path)\nbare\n"
            : "worktree \(path)\nHEAD 0123456789abcdef0123456789abcdef01234567\nbranch refs/heads/b\(path.count)\n"
    }.joined(separator: "\n")
}

private func collect(_ stream: AsyncStream<FleetUpdate>) async -> (listed: [FleetEntry], hidden: Int, entries: [String: FleetEntry], order: [String]) {
    var listed: [FleetEntry] = []
    var hidden = 0
    var entries: [String: FleetEntry] = [:]
    var order: [String] = []
    for await update in stream {
        switch update {
        case let .listed(shown, count):
            listed = shown
            hidden = count
        case let .entry(entry):
            entries[entry.path] = entry
            order.append(entry.path)
        case .listFailed: break
        }
    }
    return (listed, hidden, entries, order)
}

struct FleetLoaderTests {
    private let folder = URL(filePath: "/tmp")

    @Test func `lists first then completes each worktree`() async {
        let runner = FakeFleetRunner(listing: porcelain(["/r/main", "/r/b", "/r/a"]))
        let loader = FleetLoader(runner: runner, directoryExists: { _ in true })
        let result = await collect(loader.updates(folder: folder))

        #expect(result.listed.map(\.path) == ["/r/main", "/r/a", "/r/b"])
        #expect(result.listed.allSatisfy { $0.state == .loading })
        #expect(result.listed.first?.isMain == true)
        #expect(Set(result.entries.keys) == ["/r/main", "/r/a", "/r/b"])
        let loaded = result.entries["/r/a"]
        #expect(loaded?.state == .loaded)
        #expect(loaded?.dirty?.changed == 1)
        #expect(loaded?.tracking == Tracking(ahead: 1, behind: 0))
        #expect(loaded?.lastCommit == LastCommit(shortHash: "abc1234", subject: "Fix it", date: Date(timeIntervalSince1970: 1_700_000_000)))
    }

    @Test func `attributes tabs and marks the current worktree`() async {
        let tabID = UUID()
        let tab = FleetTab(id: tabID, title: "api", directory: "/r/b/sub", agent: .waiting)
        let runner = FakeFleetRunner(listing: porcelain(["/r/main", "/r/b"]))
        let loader = FleetLoader(runner: runner, directoryExists: { _ in true })
        let result = await collect(loader.updates(folder: folder, tabs: [tab], currentFolder: "/r/b/sub"))

        #expect(result.listed.map(\.path) == ["/r/main", "/r/b"])
        #expect(result.listed[1].isCurrent)
        #expect(!result.listed[0].isCurrent)
        #expect(result.entries["/r/b"]?.tabs == [tab])
        #expect(result.entries["/r/main"]?.tabs.isEmpty == true)
    }

    @Test func `never runs more worktrees at once than the cap`() async {
        let paths = (0 ..< 12).map { "/r/w\($0)" }
        let runner = FakeFleetRunner(listing: porcelain(paths), delay: .milliseconds(60))
        let loader = FleetLoader(runner: runner, concurrency: 3, directoryExists: { _ in true })
        let result = await collect(loader.updates(folder: folder))

        #expect(result.entries.count == 12)
        #expect(runner.maxConcurrent <= 3)
        #expect(runner.maxConcurrent >= 2)
    }

    @Test func `one failing worktree does not hide the others`() async {
        let runner = FakeFleetRunner(listing: porcelain(["/r/main", "/r/bad", "/r/ok"]), failing: ["/r/bad"])
        let loader = FleetLoader(runner: runner, directoryExists: { _ in true })
        let result = await collect(loader.updates(folder: folder))

        #expect(result.entries["/r/bad"]?.state == .failed("fatal: broken"))
        #expect(result.entries["/r/ok"]?.state == .loaded)
        #expect(result.entries["/r/main"]?.state == .loaded)
    }

    @Test func `a worktree that hangs fails on timeout while the others load`() async {
        let runner = FakeFleetRunner(listing: porcelain(["/r/main", "/r/slow"]), hanging: ["/r/slow"])
        let loader = FleetLoader(runner: runner, timeout: .milliseconds(150), directoryExists: { _ in true })
        let result = await collect(loader.updates(folder: folder))

        guard case let .failed(message)? = result.entries["/r/slow"]?.state else {
            Issue.record("expected a failed entry")
            return
        }
        #expect(message.contains("timed out"))
        #expect(result.entries["/r/main"]?.state == .loaded)
    }

    @Test func `missing and bare worktrees run no status`() async {
        let runner = FakeFleetRunner(listing: porcelain(["/r/bare", "/r/gone", "/r/ok"], bare: ["/r/bare"]))
        let loader = FleetLoader(runner: runner, directoryExists: { $0 != "/r/gone" })
        let result = await collect(loader.updates(folder: folder))

        #expect(result.entries["/r/gone"]?.state == .missing)
        #expect(result.entries["/r/bare"] == nil)
        #expect(result.listed.first?.state == .loaded)
        #expect(result.listed.first?.isMain == true)
        #expect(runner.statusCalls == ["/r/ok"])
    }

    @Test func `a folder check that hangs fails the entry on timeout`() async {
        let runner = FakeFleetRunner(listing: porcelain(["/r/main", "/r/mount"]))
        let loader = FleetLoader(runner: runner, timeout: .milliseconds(100), directoryExists: { path in
            if path == "/r/mount" { Thread.sleep(forTimeInterval: 0.5) }
            return true
        })
        let result = await collect(loader.updates(folder: folder))

        guard case .failed? = result.entries["/r/mount"]?.state else {
            Issue.record("expected a failed entry")
            return
        }
        #expect(result.entries["/r/main"]?.state == .loaded)
    }

    @Test func `a fleet of one works`() async {
        let runner = FakeFleetRunner(listing: porcelain(["/r/only"]))
        let loader = FleetLoader(runner: runner, directoryExists: { _ in true })
        let result = await collect(loader.updates(folder: folder))

        #expect(result.listed.count == 1)
        #expect(result.entries["/r/only"]?.isMain == true)
    }

    @Test func `shows at most the limit and reports the rest`() async {
        let paths = (0 ..< 8).map { "/r/w\($0)" }
        let runner = FakeFleetRunner(listing: porcelain(paths))
        let loader = FleetLoader(runner: runner, limit: 5, directoryExists: { _ in true })
        let result = await collect(loader.updates(folder: folder))

        #expect(result.listed.count == 5)
        #expect(result.hidden == 3)
        #expect(result.entries.count == 5)
    }

    @Test func `closing the stream cancels running git calls`() async throws {
        let runner = FakeFleetRunner(listing: porcelain(["/r/a", "/r/b"]), hanging: ["/r/a", "/r/b"])
        let loader = FleetLoader(runner: runner, directoryExists: { _ in true })
        for await update in loader.updates(folder: folder) {
            guard case .listed = update else { continue }
            for _ in 0 ..< 100 where runner.activeCalls < 2 {
                try await Task.sleep(for: .milliseconds(20))
            }
            #expect(runner.activeCalls == 2)
            break
        }
        for _ in 0 ..< 100 where runner.activeCalls > 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(runner.activeCalls == 0)
        #expect(runner.cancelledCalls == 2)
    }

    @Test func `a folder that is not a repository reports a list failure`() async {
        struct NotARepository: GitRunner {
            func run(_ arguments: [String], in folder: URL) async throws(GitError) -> GitOutput {
                GitOutput(status: 128, standardOutput: "", standardError: "fatal: not a git repository")
            }
        }
        var updates: [FleetUpdate] = []
        for await update in FleetLoader(runner: NotARepository()).updates(folder: folder) { updates.append(update) }
        #expect(updates == [.listFailed(message: GitError.notARepository(folder: "/tmp").message)])
    }
}
