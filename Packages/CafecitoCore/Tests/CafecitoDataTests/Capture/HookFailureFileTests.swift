import CafecitoData
import Darwin
import Foundation
import Testing

struct HookFailureFileTests {
    @Test func `named pipe returns an error promptly`() async throws {
        try await withTemporaryDirectory { directory in
            let fifo = directory.appending(path: "tab.failure").path
            try #require(mkfifo(fifo, 0o600) == 0)

            // Unblock a regressed blocking reader so the test can fail instead of hanging.
            DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                let writer = open(fifo, O_WRONLY | O_NONBLOCK)
                if writer >= 0 { close(writer) }
            }

            let start = ContinuousClock.now
            let result = HookFailureFile().read(for: directory.appending(path: "tab.jsonl"))
            #expect(ContinuousClock.now - start < .seconds(2))
            #expect(result?.hasPrefix("Could not read the hook failure file") == true)
        }
    }

    @Test func `refuses symbolic links`() async throws {
        try await withTemporaryDirectory { directory in
            let target = directory.appending(path: "target")
            try Data("some failure".utf8).write(to: target)
            try FileManager.default.createSymbolicLink(at: directory.appending(path: "tab.failure"), withDestinationURL: target)
            let result = HookFailureFile().read(for: directory.appending(path: "tab.jsonl"))
            #expect(result?.hasPrefix("Could not read the hook failure file") == true)
        }
    }

    @Test func `missing failure file returns nil`() async throws {
        try await withTemporaryDirectory { directory in
            #expect(HookFailureFile().read(for: directory.appending(path: "tab.jsonl")) == nil)
        }
    }

    @Test(arguments: ["", " \nsecond line"])
    func `empty first line returns nil`(text: String) async throws {
        try await withTemporaryDirectory { directory in
            try Data(text.utf8).write(to: directory.appending(path: "tab.failure"))
            #expect(HookFailureFile().read(for: directory.appending(path: "tab.jsonl")) == nil)
        }
    }

    @Test func `long failure lines are truncated`() async throws {
        try await withTemporaryDirectory { directory in
            let text = String(repeating: "a", count: 1000)
            try Data(text.utf8).write(to: directory.appending(path: "tab.failure"))
            #expect(HookFailureFile().read(for: directory.appending(path: "tab.jsonl")) == String(text.prefix(300)))
        }
    }

    @Test func `invalid UTF-8 is decoded lossily`() async throws {
        try await withTemporaryDirectory { directory in
            try Data([0x61, 0xff, 0x62, 0x0a, 0x63]).write(to: directory.appending(path: "tab.failure"))
            #expect(HookFailureFile().read(for: directory.appending(path: "tab.jsonl")) == "a�b")
        }
    }
}
