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

private final class BundleToken {}

@Suite("Reporter plugin")
struct ReporterPluginTests {
    private static let expected: [(hook: String, kind: ActivityEvent.Kind)] = [
        ("SessionStart", .sessionStarted),
        ("UserPromptSubmit", .promptSubmitted),
        ("PreToolUse", .toolStarted),
        ("PermissionRequest", .permissionRequested),
        ("PostToolUse", .toolFinished),
        ("PostToolUseFailure", .toolFailed),
        ("Notification", .notification),
        ("PreCompact", .compactionStarted),
        ("SubagentStart", .subagentStarted),
        ("SubagentStop", .subagentStopped),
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

    @Test func `does nothing when the app set no recorder`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab.jsonl", directoryHint: .notDirectory)
            let status = try run(try command(for: "Stop"), eventFile: file, in: directory, usesRecorder: false)
            #expect(status == 0)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test func `the recorder writes a private file with the text left out`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab.jsonl", directoryHint: .notDirectory)
            let payload = Data(#"{"session_id":"s1","prompt":"secret"}"#.utf8)

            #expect(try run(try command(for: "UserPromptSubmit"), eventFile: file, in: directory, payload: payload) == 0)

            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.contains(#""session_id":"s1""#))
            #expect(!text.contains("secret"))
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            #expect(attributes[.posixPermissions] as? Int == 0o600)
        }
    }

    @Test func `a change of capture mode applies to the next event of a running tab`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab.jsonl", directoryHint: .notDirectory)
            let hook = try command(for: "UserPromptSubmit")
            let steps: [(mode: CaptureMode, prompt: String)] = [
                (.full, "first"), (.metadataOnly, "second"), (.off, "third"), (.full, "fourth"),
            ]

            for step in steps {
                let payload = Data(#"{"prompt":"\#(step.prompt)"}"#.utf8)
                #expect(try run(hook, eventFile: file, in: directory, captureMode: step.mode, payload: payload) == 0)
            }

            let events = try await FileEventLog(url: file).events()
            #expect(events.map(\.detail?.prompt) == ["first", nil, "fourth"])
        }
    }

    @Test(arguments: [nil, "everything"])
    func `records nothing and says why when the capture mode is unknown`(content: String?) async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab.jsonl", directoryHint: .notDirectory)
            if let content {
                try Data(content.utf8).write(to: directory.appending(path: "tab.capture"))
            }

            let status = try run(try command(for: "Stop"), eventFile: file, in: directory, captureMode: nil)

            #expect(status == 1)
            #expect(!FileManager.default.fileExists(atPath: file.path))
        }
    }

    @Test func `parallel writers do not mix lines`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab.jsonl", directoryHint: .notDirectory)
            let prompt = String(repeating: "x", count: 2000)
            let payload = Data(#"{"prompt":"\#(prompt)"}"#.utf8)
            let input = directory.appending(path: "payload.json", directoryHint: .notDirectory)
            try payload.write(to: input)
            try CaptureModeFiles().write(.full, for: file)
            let script = "for i in 1 2 3 4 5 6 7 8; do (for j in 1 2 3 4 5 6 7 8 9 10; do "
                + "\"$CAFECITO_RECORDER\" prompt_submitted < \"$INPUT\"; done) & done; wait"
            let process = Process()
            process.executableURL = URL(filePath: "/bin/sh")
            process.arguments = ["-c", script]
            process.environment = [
                ActivityFiles.environmentKey: file.path,
                ActivityFiles.recorderEnvironmentKey: recorder.path,
                "INPUT": input.path,
            ]
            try process.run()
            process.waitUntilExit()

            let events = try await FileEventLog(url: file).events()

            #expect(events.count == 80)
            #expect(events.allSatisfy { $0.detail?.prompt == prompt })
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
            let file = directory.appending(path: "tab.jsonl", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            let status = try run(try command(for: "PreToolUse"), eventFile: file, in: directory)
            #expect(status == 1)
        }
    }

    @Test func `records nothing when the event kind is missing`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "tab.jsonl", directoryHint: .notDirectory)
            let status = try run("\"$CAFECITO_RECORDER\"", eventFile: file, in: directory)
            #expect(status == 0)
            #expect(!FileManager.default.fileExists(atPath: file.path))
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

    private var recorder: URL {
        Bundle(for: BundleToken.self).bundleURL
            .deletingLastPathComponent()
            .appending(path: "CafecitoRecorder", directoryHint: .notDirectory)
    }

    private func command(for hook: String) throws -> String {
        try #require(try configuration().hooks[hook]?.first?.hooks.first?.command)
    }

    private func configuration() throws -> HookConfiguration {
        let data = try Data(contentsOf: plugin.appending(path: "hooks/hooks.json"))
        return try JSONDecoder().decode(HookConfiguration.self, from: data)
    }

    private func run(
        _ command: String,
        eventFile: URL?,
        in directory: URL,
        usesRecorder: Bool = true,
        captureMode: CaptureMode? = .metadataOnly,
        payload: Data = Data(repeating: 0x20, count: 200_000),
    ) throws -> Int32 {
        let input = directory.appending(path: "hook-input.json", directoryHint: .notDirectory)
        try payload.write(to: input)
        if let eventFile, let captureMode {
            try CaptureModeFiles().write(captureMode, for: eventFile)
        }
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", command]
        var environment = ["PATH": "/usr/bin:/bin"]
        environment[ActivityFiles.recorderEnvironmentKey] = usesRecorder ? recorder.path : nil
        environment[ActivityFiles.environmentKey] = eventFile?.path
        process.environment = environment
        process.standardError = FileHandle.nullDevice
        process.standardInput = try FileHandle(forReadingFrom: input)
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}

@Suite("Bundled plugin")
struct BundledPluginTests {
    private let source = URL(filePath: #filePath)
        .appending(path: "../../../../../integrations/claude-code", directoryHint: .isDirectory)
        .standardizedFileURL

    private func bundle(copyingInto directory: URL) throws -> Bundle {
        let resources = directory.appending(path: "Test.app/Contents/Resources", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: source, to: resources.appending(path: "claude-code", directoryHint: .isDirectory))
        return try #require(Bundle(url: directory.appending(path: "Test.app", directoryHint: .isDirectory)))
    }

    @Test func `finds the plugin folder with its structure in the app`() async throws {
        try await withTemporaryDirectory { directory in
            let bundle = try bundle(copyingInto: directory)

            let plugin = ReporterPlugin.bundled(bundle)

            let folder = try #require(plugin.directory)
            #expect(folder.lastPathComponent == "claude-code")
            for path in [".claude-plugin/plugin.json", "hooks/hooks.json", "skills/session-reporter/SKILL.md"] {
                let bundled = try Data(contentsOf: folder.appending(path: path, directoryHint: .notDirectory))
                #expect(bundled == (try Data(contentsOf: source.appending(path: path, directoryHint: .notDirectory))))
            }
            #expect(try !plugin.hooks().isEmpty)
            #expect(try ReporterSkill(bundle: bundle).text().hasPrefix("---"))
        }
    }

    @Test func `reports no plugin when the app has no plugin folder`() async throws {
        try await withTemporaryDirectory { directory in
            let resources = directory.appending(path: "Empty.app/Contents/Resources", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
            let bundle = try #require(Bundle(url: directory.appending(path: "Empty.app", directoryHint: .isDirectory)))

            let plugin = ReporterPlugin.bundled(bundle)

            #expect(plugin.directory == nil)
            #expect(throws: (any Error).self) { try plugin.hooks() }
            #expect(throws: (any Error).self) { try ReporterSkill(bundle: bundle).text() }
        }
    }
}
