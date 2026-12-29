import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("Zsh integration")
struct ZshIntegrationTests {
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "cafecito-zsh-\(UUID().uuidString)", directoryHint: .isDirectory)

    @Test
    func `only zsh is covered`() {
        #expect(ZshIntegration.appliesTo(shell: "/bin/zsh"))
        #expect(!ZshIntegration.appliesTo(shell: "/bin/bash"))
    }

    @Test
    func `writes the startup files and points ZDOTDIR at them`() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = try ZshIntegration(directory: directory)
            .prepare(plugin: URL(filePath: "/plugin"), base: ["HOME": "/Users/test"])

        #expect(environment["ZDOTDIR"] == directory.path)
        #expect(environment[ZshStartupFiles.userZdotdirKey] == "/Users/test")
        #expect(environment[ZshStartupFiles.pluginDirKey] == "/plugin")
        for name in [".zshenv", ".zprofile", ".zshrc"] {
            #expect(try String(contentsOf: directory.appending(path: name), encoding: .utf8) == ZshStartupFiles.files[name])
        }
    }

    @Test
    func `keeps the user's own ZDOTDIR and omits the plugin when there is none`() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = try ZshIntegration(directory: directory)
            .prepare(plugin: nil, base: ["ZDOTDIR": "/custom", "HOME": "/Users/test"])

        #expect(environment[ZshStartupFiles.userZdotdirKey] == "/custom")
        #expect(environment[ZshStartupFiles.pluginDirKey] == nil)
    }

    @Test
    func `a ZDOTDIR that is already the generated directory is ignored`() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = try ZshIntegration(directory: directory)
            .prepare(plugin: nil, base: ["ZDOTDIR": directory.path, "HOME": "/Users/test"])

        #expect(environment[ZshStartupFiles.userZdotdirKey] == "/Users/test")
    }

    @Test
    func `an empty ZDOTDIR falls back to HOME`() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = try ZshIntegration(directory: directory)
            .prepare(plugin: nil, base: ["ZDOTDIR": "", "HOME": "/Users/test"])

        #expect(environment[ZshStartupFiles.userZdotdirKey] == "/Users/test")
    }

    @Test
    func `rewrites a stale file`() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let integration = ZshIntegration(directory: directory)
        _ = try integration.prepare(plugin: nil, base: [:])
        try "old".write(to: directory.appending(path: ".zshrc"), atomically: true, encoding: .utf8)
        _ = try integration.prepare(plugin: nil, base: [:])

        #expect(try String(contentsOf: directory.appending(path: ".zshrc"), encoding: .utf8) == ZshStartupFiles.files[".zshrc"])
    }

    @Test
    func `a directory that cannot be created is an error`() {
        let integration = ZshIntegration(directory: URL(filePath: "/dev/null/zsh"))
        #expect(throws: (any Error).self) { try integration.prepare(plugin: nil, base: [:]) }
    }
}
