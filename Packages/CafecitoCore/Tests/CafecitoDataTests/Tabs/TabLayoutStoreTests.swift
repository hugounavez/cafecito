import CafecitoCore
import CafecitoData
import Foundation
import Testing

@MainActor
@Suite("TabLayoutStore")
struct TabLayoutStoreTests {
    @Test func `flush writes decodable tabs JSON`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory)
            let layout = makeLayout()

            store.save(layout)
            store.flushNow()

            let saved = try readLayout(in: directory)
            #expect(saved == layout)
            #expect(store.failure == nil)
        }
    }

    @Test func `creates missing directories`() async throws {
        try await withTemporaryDirectory { directory in
            let nested = directory.appending(path: "a/b", directoryHint: .isDirectory)
            let store = TabLayoutStore(directory: nested)
            let layout = makeLayout()

            store.save(layout)
            store.flushNow()

            let saved = try readLayout(in: nested)
            #expect(saved == layout)
        }
    }

    @Test func `rapid saves coalesce into the latest layout`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory, debounce: .milliseconds(20))
            let latest = makeLayout()

            store.save(makeLayout())
            store.save(makeLayout())
            store.save(latest)
            store.flushNow()

            let saved = try readLayout(in: directory)
            #expect(saved == latest)
        }
    }

    @Test func `identical layouts do not rewrite the file`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory)
            let layout = makeLayout()
            let file = directory.appending(path: "tabs.json")

            store.save(layout)
            store.flushNow()
            try FileManager.default.removeItem(at: file)
            store.save(layout)
            store.flushNow()

            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test func `returning to the written layout supersedes a pending change`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory)
            let layout = makeLayout()

            store.save(layout)
            store.flushNow()
            store.save(makeLayout())
            store.save(layout)
            store.flushNow()

            let saved = try readLayout(in: directory)
            #expect(saved == layout)
        }
    }

    @Test func `atomic writes leave only tabs JSON`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory)

            store.save(makeLayout())
            store.flushNow()
            store.save(makeLayout())
            store.flushNow()

            let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            #expect(files == ["tabs.json"])
        }
    }

    @Test func `a failed layout is not retried until the layout changes`() async throws {
        try await withTemporaryDirectory { directory in
            let blocked = directory.appending(path: "blocked")
            try Data().write(to: blocked)
            let store = TabLayoutStore(directory: blocked)
            let layout = makeLayout()

            store.save(layout)
            store.flushNow()
            #expect(store.failure?.hasPrefix("Could not save your tabs: ") == true)

            try FileManager.default.removeItem(at: blocked)
            store.dismissFailure()
            store.save(layout)
            try await Task.sleep(for: .milliseconds(50))
            #expect(store.failure == nil)
            #expect(!FileManager.default.fileExists(atPath: blocked.path))

            var changed = layout
            changed.tabs[0].name = "renamed"
            store.save(changed)
            store.flushNow()
            #expect(store.failure == nil)
            let saved = try readLayout(in: blocked)
            #expect(saved == changed)
        }
    }

    @Test func `flushNow retries a failed layout`() async throws {
        try await withTemporaryDirectory { directory in
            let blocked = directory.appending(path: "blocked")
            try Data().write(to: blocked)
            let store = TabLayoutStore(directory: blocked)
            let layout = makeLayout()

            store.save(layout)
            store.flushNow()
            #expect(store.failure != nil)

            try FileManager.default.removeItem(at: blocked)
            store.flushNow()

            #expect(store.failure == nil)
            let saved = try readLayout(in: blocked)
            #expect(saved == layout)
        }
    }

    @Test func `the debounce timer writes without a flush`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory, debounce: .milliseconds(10))
            let layout = makeLayout()

            store.save(layout)
            try await wait { FileManager.default.fileExists(atPath: directory.appending(path: "tabs.json").path) }

            let saved = try readLayout(in: directory)
            #expect(saved == layout)
        }
    }

    @Test func `flushNow writes the pending layout synchronously`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory)
            let layout = makeLayout()

            store.save(layout)
            store.flushNow()

            let saved = try readLayout(in: directory)
            #expect(saved == layout)
        }
    }

    @Test func `dismiss clears the failure`() async throws {
        try await withTemporaryDirectory { directory in
            let blocked = directory.appending(path: "blocked")
            try Data().write(to: blocked)
            let store = TabLayoutStore(directory: blocked)

            store.save(makeLayout())
            store.flushNow()

            #expect(store.failure != nil)
            store.dismissFailure()
            #expect(store.failure == nil)
        }
    }

    @Test func `missing file is first launch`() async throws {
        try await withTemporaryDirectory { directory in
            let store = TabLayoutStore(directory: directory)
            guard case .firstLaunch = store.load() else {
                Issue.record("Expected first launch")
                return
            }
            #expect(store.failure == nil)
        }
    }

    @Test func `valid layout is restored`() async throws {
        try await withTemporaryDirectory { directory in
            let layout = makeLayout()
            try JSONEncoder().encode(layout).write(to: directory.appending(path: "tabs.json"))
            let store = TabLayoutStore(directory: directory)
            guard case let .restored(restored, notices) = store.load() else {
                Issue.record("Expected restored layout")
                return
            }
            #expect(restored == layout)
            #expect(notices.isEmpty)
        }
    }

    @Test(arguments: [Data("corrupt".utf8), Data("{\"version\":99}".utf8)])
    func `damaged file is moved aside`(data: Data) async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tabs.json")
            let damaged = directory.appending(path: "tabs.json.damaged")
            try data.write(to: file)
            let store = TabLayoutStore(directory: directory)
            guard case let .damaged(reason) = store.load() else {
                Issue.record("Expected damaged layout")
                return
            }
            #expect(reason.contains("tabs.json.damaged"))
            #expect(!FileManager.default.fileExists(atPath: file.path))
            #expect(try Data(contentsOf: damaged) == data)

            let layout = makeLayout()
            store.save(layout)
            store.flushNow()
            #expect(try readLayout(in: directory) == layout)
            #expect(try Data(contentsOf: damaged) == data)
        }
    }

    @Test func `older damaged file is replaced`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tabs.json")
            let damaged = directory.appending(path: "tabs.json.damaged")
            let data = Data("new damage".utf8)
            try Data("old damage".utf8).write(to: damaged)
            try data.write(to: file)
            let store = TabLayoutStore(directory: directory)
            guard case .damaged = store.load() else {
                Issue.record("Expected damaged layout")
                return
            }
            #expect(try Data(contentsOf: damaged) == data)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test func `failed move aside blocks further writes`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tabs.json")
            let damaged = directory.appending(path: "tabs.json.damaged", directoryHint: .isDirectory)
            let data = Data("corrupt".utf8)
            try data.write(to: file)
            try FileManager.default.createDirectory(at: damaged, withIntermediateDirectories: true)
            try Data().write(to: damaged.appending(path: "keep"))
            let store = TabLayoutStore(directory: directory)
            guard case let .damaged(reason) = store.load() else {
                Issue.record("Expected damaged layout")
                return
            }
            #expect(reason.contains("could not be moved aside"))
            #expect(store.failure != nil)
            store.save(makeLayout())
            store.flushNow()
            store.dismissFailure()
            store.save(makeLayout())
            store.flushNow()
            #expect(try Data(contentsOf: file) == data)
            #expect(FileManager.default.fileExists(atPath: damaged.appending(path: "keep").path))
        }
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0 ..< 300 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }

    private func makeLayout() -> TabLayout {
        let tab = TabLayout.Tab(id: UUID(), name: "tab 1", directory: "/tmp")
        return TabLayout(tabs: [tab], selected: tab.id)
    }

    private func readLayout(in directory: URL) throws -> TabLayout {
        let data = try Data(contentsOf: directory.appending(path: "tabs.json"))
        return try JSONDecoder().decode(TabLayout.self, from: data)
    }
}
