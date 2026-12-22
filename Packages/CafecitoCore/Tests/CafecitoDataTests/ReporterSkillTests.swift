@testable import CafecitoData
import Foundation
import Testing

@Suite("Reporter skill")
struct ReporterSkillTests {
    private let pluginSkill = URL(filePath: #filePath)
        .appending(
            path: "../../../../../integrations/claude-code/skills/session-reporter/SKILL.md",
            directoryHint: .notDirectory,
        )
        .standardizedFileURL

    @Test func `shows the exact text the plugin ships`() throws {
        let shipped = try Data(contentsOf: pluginSkill)

        let text = try ReporterSkill(url: pluginSkill).text()

        #expect(Data(text.utf8) == shipped)
    }

    @Test func `the shipped skill is named after its folder and can only be started by the user`() throws {
        let text = try ReporterSkill(url: pluginSkill).text()
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let end = try #require(lines.dropFirst().firstIndex(of: "---"))
        let frontmatter = Array(lines[1 ..< end])

        #expect(lines.first == "---")
        #expect(frontmatter.contains("name: session-reporter"))
        #expect(frontmatter.contains("disable-model-invocation: true"))
        #expect(frontmatter.contains("allowed-tools: []"))
        #expect(pluginSkill.deletingLastPathComponent().lastPathComponent == "session-reporter")
    }

    @Test func `fails with an error when the file is missing`() {
        let missing = URL(filePath: "/nonexistent/SKILL.md")

        #expect(throws: (any Error).self) { try ReporterSkill(url: missing).text() }
        #expect(throws: (any Error).self) { try ReporterSkill(url: nil).text() }
    }

    @Test func `fails with an error when the file is not text`() async throws {
        try await withTemporaryDirectory { directory in
            let file = directory.appending(path: "SKILL.md", directoryHint: .notDirectory)
            try Data([0xFF, 0xFE, 0x00]).write(to: file)

            #expect(throws: (any Error).self) { try ReporterSkill(url: file).text() }
        }
    }
}
