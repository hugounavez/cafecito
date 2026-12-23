import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@Suite("Shell launcher")
struct ShellLauncherTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "cafecito-launcher-\(UUID().uuidString)", directoryHint: .isDirectory)

    @Test("zsh with a plugin folder gets the integration environment")
    func integrates() throws {
        try makePlugin()
        defer { try? FileManager.default.removeItem(at: root) }
        let launch = ShellLauncher(shell: "/bin/zsh", plugin: root, directory: root.appending(path: "shell"))
            .launch(base: ["HOME": "/Users/test"])

        #expect(launch.notice == nil)
        #expect(launch.environment.contains("ZDOTDIR=\(root.appending(path: "shell").path)"))
        #expect(launch.environment.contains("\(ZshStartupFiles.pluginDirKey)=\(root.path)"))
        #expect(launch.environment.contains("\(ZshStartupFiles.userZdotdirKey)=/Users/test"))
    }

    @Test("an empty plugin folder counts as missing")
    func emptyPlugin() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let launch = ShellLauncher(shell: "/bin/zsh", plugin: root, directory: root.appending(path: "shell")).launch(base: [:])
        #expect(launch.environment.isEmpty)
        #expect(launch.notice?.contains("plugin is missing") == true)
    }

    @Test("a missing plugin folder gives a notice and no environment")
    func missingPlugin() {
        let shell = root.appending(path: "shell")
        for plugin in [nil, root.appending(path: "absent")] {
            let launch = ShellLauncher(shell: "/bin/zsh", plugin: plugin, directory: shell).launch(base: [:])
            #expect(launch.environment.isEmpty)
            #expect(launch.notice?.contains("plugin is missing") == true)
        }
        #expect(!FileManager.default.fileExists(atPath: shell.path))
    }

    @Test("a directory that cannot be written gives a notice")
    func unwritable() throws {
        try makePlugin()
        defer { try? FileManager.default.removeItem(at: root) }
        let blocker = root.appending(path: "file")
        try Data().write(to: blocker)
        let launch = ShellLauncher(shell: "/bin/zsh", plugin: root, directory: blocker.appending(path: "shell")).launch(base: [:])

        #expect(launch.environment.isEmpty)
        #expect(launch.notice?.contains("shell integration") == true)
    }

    @Test("other shells are left alone")
    func otherShell() {
        let launch = ShellLauncher(shell: "/bin/bash", plugin: root, directory: root).launch(base: [:])
        #expect(launch == ShellLaunch(environment: [], notice: nil))
    }

    private func makePlugin() throws {
        let manifest = root.appending(path: ".claude-plugin", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: manifest, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: manifest.appending(path: "plugin.json"))
    }
}
