@testable import CafecitoData
import Foundation
import Testing

@Suite("Terminal settings")
struct TerminalSettingTests {
    private let home = URL(filePath: "/home-stand-in", directoryHint: .isDirectory)
    private let root = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)

    @Test func emptySettings() {
        let folder = TerminalSetting.resolveFolder(configured: "", home: home)
        let shell = TerminalSetting.resolveShell(configured: "", loginShell: "/bin/bash")
        #expect(folder.directory == home)
        #expect(folder.notice == nil)
        #expect(shell.path == "/bin/bash")
        #expect(shell.notice == nil)
    }

    @Test func validFolder() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let result = TerminalSetting.resolveFolder(configured: root.path, home: home)
        #expect(result.directory == root)
        #expect(result.notice == nil)
    }

    @Test func missingFolder() {
        let result = TerminalSetting.resolveFolder(configured: root.path, home: home)
        #expect(result.directory == home)
        #expect(result.notice?.contains(root.path) == true)
        #expect(result.notice?.contains("does not exist") == true)
    }

    @Test func fileInsteadOfFolder() throws {
        try Data().write(to: root)
        defer { try? FileManager.default.removeItem(at: root) }

        let result = TerminalSetting.resolveFolder(configured: root.path, home: home)
        #expect(result.directory == home)
        #expect(result.notice?.contains("is not a folder") == true)
    }

    @Test func inaccessibleFolder() throws {
        try #require(getuid() != 0, "root can open any folder")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
            try? FileManager.default.removeItem(at: root)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: root.path)

        let result = TerminalSetting.resolveFolder(configured: root.path, home: home)
        #expect(result.directory == home)
        #expect(result.notice?.contains("cannot be opened") == true)
    }

    @Test func tildeExpansion() {
        let result = TerminalSetting.resolveFolder(configured: "~", home: home)
        #expect(result.directory == NewTabDirectory.home)
        #expect(result.notice == nil)
    }

    @Test func validShell() {
        let result = TerminalSetting.resolveShell(configured: "/bin/zsh", loginShell: "/bin/bash")
        #expect(result.path == "/bin/zsh")
        #expect(result.notice == nil)
    }

    @Test func missingShell() {
        let result = TerminalSetting.resolveShell(configured: root.path, loginShell: "/bin/bash")
        #expect(result.path == "/bin/bash")
        #expect(result.notice == "The shell \(root.path) does not exist, so the new tab started /bin/bash instead.")
    }

    @Test func directoryInsteadOfShell() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let result = TerminalSetting.resolveShell(configured: root.path, loginShell: "/bin/bash")
        #expect(result.path == "/bin/bash")
        #expect(result.notice?.contains("is not a file") == true)
    }

    @Test func nonExecutableShell() throws {
        try Data().write(to: root)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: root.path)

        let result = TerminalSetting.resolveShell(configured: root.path, loginShell: "/bin/bash")
        #expect(result.path == "/bin/bash")
        #expect(result.notice?.contains("is not executable") == true)
    }

    @Test func symbolicLinkShell() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let link = root.appending(path: "shell")
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "/bin/zsh")

        let result = TerminalSetting.resolveShell(configured: link.path, loginShell: "/bin/bash")
        #expect(result.path == link.path)
        #expect(result.notice == nil)

        let directoryLink = root.appending(path: "directory")
        try FileManager.default.createSymbolicLink(atPath: directoryLink.path, withDestinationPath: "/bin")
        #expect(TerminalSetting.shellProblem(directoryLink.path)?.contains("is not a file") == true)
    }

    @Test func invalidLoginShell() {
        let result = TerminalSetting.resolveShell(configured: "", loginShell: root.path)
        #expect(result.path == "/bin/zsh")
        #expect(result.notice == nil)

        let invalid = TerminalSetting.resolveShell(configured: root.path, loginShell: nil)
        #expect(invalid.path == "/bin/zsh")
        #expect(invalid.notice?.contains("/bin/zsh instead") == true)
    }

    @Test func defaultsReadAndTrim() throws {
        let suite = "cafecito-terminal-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(TerminalSetting.configuredFolder(in: defaults) == "")
        #expect(TerminalSetting.configuredShell(in: defaults) == "")

        defaults.set("  ~/Projects \n", forKey: TerminalSetting.folderKey)
        defaults.set(" /bin/zsh \t", forKey: TerminalSetting.shellKey)
        #expect(TerminalSetting.configuredFolder(in: defaults) == "~/Projects")
        #expect(TerminalSetting.configuredShell(in: defaults) == "/bin/zsh")
    }

    @Test("relative paths are rejected")
    func relative() {
        #expect(TerminalSetting.folderProblem("projects")?.contains("absolute") == true)
        #expect(TerminalSetting.shellProblem("zsh")?.contains("absolute") == true)
        #expect(TerminalSetting.resolveShell(configured: "zsh", loginShell: "/bin/zsh").notice != nil)
    }
}
