import CafecitoCore
import Foundation

public struct ZshIntegration {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public static func appliesTo(shell: String) -> Bool {
        URL(fileURLWithPath: shell).lastPathComponent == "zsh"
    }

    /// Writes the startup files and returns the environment entries that make zsh read them.
    /// `base` is the environment the shell would otherwise get, used to find the user's own ZDOTDIR.
    public func prepare(plugin: URL?, base: [String: String]) throws -> [String: String] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, contents) in ZshStartupFiles.files {
            let url = directory.appending(path: name)
            try contents.write(to: url, atomically: true, encoding: .utf8)
        }
        var environment = [
            "ZDOTDIR": directory.path,
            ZshStartupFiles.userZdotdirKey: userZdotdir(base: base),
        ]
        if let plugin {
            environment[ZshStartupFiles.pluginDirKey] = plugin.path
        }
        return environment
    }

    private func userZdotdir(base: [String: String]) -> String {
        if let value = base["ZDOTDIR"], !value.isEmpty, value != directory.path { return value }
        return base["HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory()
    }
}
