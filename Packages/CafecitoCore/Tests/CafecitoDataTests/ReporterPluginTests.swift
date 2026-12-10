import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

private struct HookConfiguration: Decodable {
    struct Group: Decodable {
        let hooks: [Hook]
        let matcher: String?
    }

    struct Hook: Decodable {
        let command: String
    }

    let hooks: [String: [Group]]
}

@Suite("Reporter plugin")
struct ReporterPluginTests {
    private static let expected: [(hook: String, kind: ActivityEvent.Kind)] = [
        ("SessionStart", .sessionStarted),
        ("PreToolUse", .toolStarted),
        ("PostToolUseFailure", .toolFailed),
        ("Stop", .turnFinished),
        ("SessionEnd", .sessionEnded),
    ]

    private let plugin = URL(filePath: #filePath)
        .appending(path: "../../../../../integrations/claude-code", directoryHint: .isDirectory)
        .standardizedFileURL

    @Test func `does nothing outside a Cafecito tab`() async throws {
        try await withTemporaryDirectory { directory in
            let status = try run(try command(for: "Stop"), eventFile: nil, in: directory)
            #expect(status == 0)
        }
    }

    @Test func `each hook writes an event the app understands`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab events.jsonl", directoryHint: .notDirectory)
            for entry in Self.expected {
                #expect(try run(try command(for: entry.hook), eventFile: file, in: directory) == 0)
            }

            let events = try await FileEventLog(url: file).events()

            #expect(events.map(\.kind) == Self.expected.map(\.kind))
            #expect(events.allSatisfy { abs($0.timestamp.timeIntervalSinceNow) < 60 })
        }
    }

    @Test func `fails without blocking Claude when the file cannot be written`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "missing/tab.jsonl", directoryHint: .notDirectory)
            let status = try run(try command(for: "PreToolUse"), eventFile: file, in: directory)
            #expect(status == 1)
        }
    }

    @Test func `ignores the session start that follows a compaction`() throws {
        let matcher = try #require(try configuration().hooks["SessionStart"]?.first?.matcher)
        #expect(matcher.split(separator: "|").sorted() == ["clear", "fork", "resume", "startup"])
    }

    @Test func `registers only the hooks the app understands`() throws {
        let hooks = try configuration().hooks.keys.sorted()
        #expect(hooks == Self.expected.map(\.hook).sorted())
    }

    private func command(for hook: String) throws -> String {
        try #require(try configuration().hooks[hook]?.first?.hooks.first?.command)
    }

    private func configuration() throws -> HookConfiguration {
        let data = try Data(contentsOf: plugin.appending(path: "hooks/hooks.json"))
        return try JSONDecoder().decode(HookConfiguration.self, from: data)
    }

    private func run(_ command: String, eventFile: URL?, in directory: URL) throws -> Int32 {
        let input = directory.appending(path: "hook-input.json", directoryHint: .notDirectory)
        try Data(repeating: 0x20, count: 200_000).write(to: input)
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", command]
        var environment = ["CLAUDE_PLUGIN_ROOT": plugin.path, "PATH": "/usr/bin:/bin"]
        environment[ActivityFiles.environmentKey] = eventFile?.path
        process.environment = environment
        process.standardError = FileHandle.nullDevice
        process.standardInput = try FileHandle(forReadingFrom: input)
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}
