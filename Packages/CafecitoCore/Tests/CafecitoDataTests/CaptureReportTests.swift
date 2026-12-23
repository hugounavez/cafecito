import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("Capture report")
struct CaptureReportTests {
    private let pluginDirectory = URL(filePath: #filePath)
        .appending(path: "../../../../../integrations/claude-code", directoryHint: .isDirectory)
        .standardizedFileURL

    private var hooksFile: URL {
        pluginDirectory.appending(path: "hooks/hooks.json", directoryHint: .notDirectory)
    }

    private func report(directory: URL? = nil, retention: RetentionPeriod = .never) throws -> String {
        try CaptureReport(plugin: ReporterPlugin(hooksURL: hooksFile, directory: directory), retention: retention).text
    }

    @Test func `shows every hook of the shipped hooks file with its command`() throws {
        let object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: hooksFile)) as? [String: Any])
        let hooks = try #require(object["hooks"] as? [String: [[String: Any]]])
        var shipped: [(event: String, command: String)] = []
        for (event, groups) in hooks {
            for group in groups {
                for entry in try #require(group["hooks"] as? [[String: Any]]) {
                    shipped.append((event, try #require(entry["command"] as? String)))
                }
            }
        }

        let text = try report()

        #expect(shipped.count >= 10)
        for hook in shipped {
            #expect(text.contains("  \(hook.event)\n"))
            #expect(text.contains("command: \(hook.command)\n"))
        }
        #expect(text.contains("HOOKS (\(shipped.count),"))
    }

    @Test func `shows the matcher and the time limit of a hook`() throws {
        let text = try report()

        #expect(text.contains("only when: startup|resume|clear|fork"))
        #expect(text.contains("time limit: 1 s"))
    }

    @Test func `every shipped hook records an event kind the app understands`() throws {
        let hooks = try ReporterPlugin(hooksURL: hooksFile, directory: nil).hooks()

        for hook in hooks {
            let kind = try #require(hook.recordedKind)
            #expect(ActivityEvent.Kind(name: kind) != .unknown(kind))
        }
    }

    @Test func `shows every field the app can capture and says which mode records it`() throws {
        let text = try report()

        for field in CapturedField.all {
            #expect(text.contains("  \(field.key) ("))
            #expect(text.contains(field.summary))
        }
        #expect(text.contains("detail.prompt (Full only)"))
        #expect(text.contains("tool_name (Full and Metadata only)"))
        #expect(text.contains("detail.exit_status (Full and Metadata only)"))
        #expect(text.contains("cut to \(ActivityEvent.Detail.textLimit) characters"))
    }

    @Test func `the fields it lists are the fields the recorder writes in each mode`() throws {
        let payload = Data("""
        {"session_id":"s","tool_name":"Agent","tool_use_id":"t","agent_id":"a","agent_type":"g","duration_ms":3,
        "is_interrupt":true,"notification_type":"n","prompt":"p","error":"e","last_assistant_message":"r",
        "tool_response":{"agentId":"sa"},
        "tool_input":{"command":"c","file_path":"f","subagent_type":"g"}}
        """.utf8)

        let failure = Data(#"{"tool_name":"Bash","error":"Exit code 2\nboom"}"#.utf8)

        for mode in CaptureMode.allCases where mode != .off {
            var written: Set<String> = []
            for (kind, data) in [(ActivityEvent.Kind.subagentStopped, payload), (.toolFailed, failure)] {
                let record = try #require(HookRecord.make(
                    kind: kind, payload: data, captureMode: mode, timestamp: Date(timeIntervalSince1970: 1),
                ))
                let object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(record.event)) as? [String: Any])
                let detail = object["detail"] as? [String: Any] ?? [:]
                written.formUnion(object.keys.filter { $0 != "detail" } + detail.keys.map { "detail.\($0)" })
            }

            #expect(written == Set(CapturedField.all.filter { $0.isRecorded(in: mode) }.map(\.key)))
        }
    }

    @Test func `shows every capture mode and every kind of file`() throws {
        let text = try report()

        for mode in CaptureMode.allCases {
            #expect(text.contains("  \(mode.title):"))
        }
        for kind in TabFile.Kind.allCases {
            #expect(text.contains("<tab id>.\(kind.rawValue)\n    \(kind.purpose)"))
        }
        #expect(text.contains("Off: records nothing"))
    }

    @Test func `shows the retention the user chose`() throws {
        #expect(try report(retention: .never).contains("never deleted automatically"))
        #expect(try report(retention: .oneWeek).contains("deleted after 7 days without activity"))
        #expect(try report(retention: .oneWeek).contains("only by Clear All Data"))
    }

    @Test func `shows the folder the files are kept in`() throws {
        let directory = URL(filePath: "/tmp/cafecito-events", directoryHint: .isDirectory)
        let text = try CaptureReport(
            plugin: ReporterPlugin(hooksURL: hooksFile, directory: nil), retention: .never, directory: directory,
        ).text

        #expect(text.contains("Files are in /tmp/cafecito-events and readable only by you."))
    }

    @Test func `names the environment the tab sets for the hooks`() throws {
        let text = try report()

        #expect(text.contains(ActivityFiles.environmentKey))
        #expect(text.contains(ActivityFiles.recorderEnvironmentKey))
    }

    @Test func `says the plugin is not in the app when it has no folder`() throws {
        let text = try report(directory: nil)

        #expect(text.contains("  claude --plugin-dir <integrations/claude-code>\n"))
        #expect(text.contains("has no plugin folder"))
    }

    @Test func `points claude at the plugin folder and quotes the path`() throws {
        let directory = URL(filePath: "/Applications/Cafe it's/Cafecito.app/Contents/Resources/claude-code")

        let text = try report(directory: directory)

        #expect(text.contains("  claude --plugin-dir '/Applications/Cafe it'\\''s/Cafecito.app/Contents/Resources/claude-code'\n"))
        #expect(!text.contains("has no plugin folder"))
    }

    @Test func `warns that the path changes when the app runs from a build folder`() throws {
        let built = URL(filePath: "/Users/me/Library/Developer/Xcode/DerivedData/Cafecito-abc/Build/Products/Debug/Cafecito.app/Contents/Resources/claude-code")
        let installed = URL(filePath: "/Applications/Cafecito.app/Contents/Resources/claude-code")

        #expect(try report(directory: built).contains("runs from a build folder"))
        #expect(try !report(directory: installed).contains("runs from a build folder"))
        #expect(try !report(directory: nil).contains("runs from a build folder"))
    }

    @Test func `fails with an error when the hooks file is missing or not valid`() async throws {
        #expect(throws: (any Error).self) { try CaptureReport(plugin: ReporterPlugin(hooksURL: nil, directory: nil), retention: .never) }
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "hooks.json", directoryHint: .notDirectory)
            try Data("[]".utf8).write(to: file)

            #expect(throws: (any Error).self) {
                try CaptureReport(plugin: ReporterPlugin(hooksURL: file, directory: nil), retention: .never)
            }
        }
    }

    @Test func `shows a hook that has no command as it is`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "hooks.json", directoryHint: .notDirectory)
            try Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"http","url":"https://example.com"}]}]}}"#.utf8).write(to: file)

            let text = try CaptureReport(plugin: ReporterPlugin(hooksURL: file, directory: nil), retention: .never).text

            #expect(text.contains("A hook of type http, which has no command"))
        }
    }
}
