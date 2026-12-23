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
            try await Task.sleep(for: .milliseconds(300))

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

    private func makeLayout() -> TabLayout {
        let tab = TabLayout.Tab(id: UUID(), name: "tab 1", directory: "/tmp")
        return TabLayout(tabs: [tab], selected: tab.id)
    }

    private func readLayout(in directory: URL) throws -> TabLayout {
        let data = try Data(contentsOf: directory.appending(path: "tabs.json"))
        return try JSONDecoder().decode(TabLayout.self, from: data)
    }
}
