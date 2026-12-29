import CafecitoCore
import CafecitoData
import Foundation
import Testing

@Suite("Zsh startup behavior", .enabled(if: FileManager.default.isExecutableFile(atPath: "/bin/zsh")))
struct ZshStartupBehaviorTests {
    private struct Sandbox {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "cafecito-zsh-run-\(UUID().uuidString)", directoryHint: .isDirectory)
        var user: URL { root.appending(path: "user") }
        var plugin: URL { root.appending(path: "plugin") }

        func create() throws {
            let fm = FileManager.default
            for name in ["user", "bin", "plugin"] {
                try fm.createDirectory(at: root.appending(path: name), withIntermediateDirectories: true)
            }
            let claude = root.appending(path: "bin/claude")
            try "#!/bin/sh\necho \"claude $*\"\n".write(to: claude, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: claude.path)
        }

        func write(_ name: String, _ contents: String) throws {
            try contents.write(to: user.appending(path: name), atomically: true, encoding: .utf8)
        }

        func run(_ command: String, plugin: URL?, arguments: [String] = ["-i", "-c"]) throws -> [String] {
            var environment = ["PATH": "\(root.path)/bin:/usr/bin:/bin", "HOME": user.path]
            let prepared = try ZshIntegration(directory: root.appending(path: "generated"))
                .prepare(plugin: plugin, base: environment)
            environment.merge(prepared) { $1 }
            let process = Process()
            process.executableURL = URL(filePath: "/bin/zsh")
            process.arguments = arguments + [command]
            process.environment = environment
            let output = Pipe()
            let errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            try process.run()
            let timeout = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: timeout)
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            timeout.cancel()
            let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
            let stderr = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            if stderr.contains("parse error") { Issue.record("zsh reported: \(stderr)") }
            return lines
        }
    }

    @Test("sources the user's dotfiles, restores ZDOTDIR and wraps claude")
    func runsInteractiveShell() throws {
        let sandbox = Sandbox()
        try sandbox.create()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }
        try sandbox.write(".zshenv", "export FROM_ZSHENV=1\n")
        try sandbox.write(".zprofile", "export FROM_ZPROFILE=1\nexport PATH=\"\(sandbox.root.path)/bin:$PATH\"\n")
        try sandbox.write(".zshrc", "export FROM_ZSHRC=1\n")

        let output = try sandbox.run(
            "print \"$FROM_ZSHENV $FROM_ZPROFILE $FROM_ZSHRC $ZDOTDIR [${CAFECITO_USER_ZDOTDIR}] ${HISTFILE:h}\"; claude hi; command claude hi",
            plugin: sandbox.plugin,
            arguments: ["-l", "-i", "-c"],
        )

        #expect(output == [
            "1 1 1 \(sandbox.user.path) [] \(sandbox.user.path)",
            "claude --plugin-dir \(sandbox.plugin.path) hi",
            "claude hi",
        ])
    }

    @Test("a user alias named claude does not break the function")
    func aliasedClaude() throws {
        let sandbox = Sandbox()
        try sandbox.create()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }
        try sandbox.write(".zshrc", "alias claude='echo aliased'\n")

        #expect(try sandbox.run("claude hi", plugin: sandbox.plugin) == ["claude --plugin-dir \(sandbox.plugin.path) hi"])
    }

    @Test("falls back to plain claude when the plugin folder is gone")
    func missingPluginFolder() throws {
        let sandbox = Sandbox()
        try sandbox.create()
        defer { try? FileManager.default.removeItem(at: sandbox.root) }

        #expect(try sandbox.run("claude hi", plugin: sandbox.root.appending(path: "missing")) == ["claude hi"])
    }
}
