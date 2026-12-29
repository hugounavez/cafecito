import Foundation

public struct ReporterSkill {
    private static let resourceName = "SKILL"
    private static let resourceExtension = "md"
    private static let subdirectory = "claude-code/skills/session-reporter"

    private let url: URL?

    public init(bundle: Bundle = .main) {
        url = bundle.url(forResource: Self.resourceName, withExtension: Self.resourceExtension, subdirectory: Self.subdirectory)
    }

    init(url: URL?) {
        self.url = url
    }

    public func text() throws -> String {
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
