import Foundation

public struct ReporterPlugin {
    public struct Hook: Sendable, Equatable, Identifiable {
        public let event: String
        public let matcher: String?
        public let command: String
        public let timeoutSeconds: Int?

        public var id: String { "\(event) \(matcher ?? "") \(command)" }

        public var recordedKind: String? {
            command.split(whereSeparator: \.isWhitespace).last.map(String.init)
        }
    }

    private static let directoryName = "claude-code"
    private static let buildFolderMarkers = ["/DerivedData/", "/Build/Products/"]

    private let hooksURL: URL?
    public let directory: URL?

    public init(hooksURL: URL?, directory: URL?) {
        self.hooksURL = hooksURL
        self.directory = directory
    }

    public static func bundled(_ bundle: Bundle = .main) -> ReporterPlugin {
        let directory = bundle.url(forResource: directoryName, withExtension: nil)
        return ReporterPlugin(
            hooksURL: directory?.appending(path: "hooks/hooks.json", directoryHint: .notDirectory),
            directory: directory,
        )
    }

    public var runsFromBuildFolder: Bool {
        guard let path = directory?.path else { return false }
        return Self.buildFolderMarkers.contains { path.contains($0) }
    }

    public func hooks() throws -> [Hook] {
        guard let hooksURL else { throw CocoaError(.fileNoSuchFile) }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: hooksURL))
        return file.hooks.keys.sorted().flatMap { event in
            (file.hooks[event] ?? []).flatMap { group in
                group.hooks.map { entry in
                    Hook(
                        event: event,
                        matcher: group.matcher,
                        command: entry.command ?? "A hook of type \(entry.type), which has no command",
                        timeoutSeconds: entry.timeout,
                    )
                }
            }
        }
    }

    public func commandLine() -> String {
        guard let directory else { return "claude --plugin-dir <integrations/claude-code>" }
        return "claude --plugin-dir \(Self.quoted(directory.path))"
    }

    private static func quoted(_ path: String) -> String {
        "'" + path.replacing("'", with: "'\\''") + "'"
    }

    private struct File: Decodable {
        struct Group: Decodable {
            let matcher: String?
            let hooks: [Entry]
        }

        struct Entry: Decodable {
            let type: String
            let command: String?
            let timeout: Int?
        }

        let hooks: [String: [Group]]
    }
}
