import Foundation

public struct ShellLaunch: Equatable {
    public let environment: [String]
    public let notice: String?
}

public struct ShellLauncher {
    public static var standardDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Cafecito/Shell", directoryHint: .isDirectory)
    }

    private let directory: URL
    private let integration: ZshIntegration
    private let shell: String
    private let plugin: URL?

    public var pluginDirectory: URL? {
        guard let plugin, FileManager.default.fileExists(atPath: plugin.appending(path: ".claude-plugin/plugin.json").path) else {
            return nil
        }
        return plugin
    }

    public init(
        shell: String,
        plugin: URL?,
        directory: URL = ShellLauncher.standardDirectory,
    ) {
        self.directory = directory
        self.integration = ZshIntegration(directory: directory)
        self.plugin = plugin
        self.shell = shell
    }

    /// Extra environment entries for a new shell. On any problem the shell still starts, plain, with a notice to show.
    public func launch(wrapsClaude: Bool = true, base: [String: String] = ProcessInfo.processInfo.environment) -> ShellLaunch {
        guard wrapsClaude else {
            return ShellLaunch(environment: [], notice: nil)
        }
        guard ZshIntegration.appliesTo(shell: shell) else {
            return ShellLaunch(environment: [], notice: nil)
        }
        guard let plugin = pluginDirectory else {
            return ShellLaunch(environment: [], notice: "The Cafecito plugin is missing from the app, so claude runs without activity capture.")
        }
        do {
            let entries = try integration.prepare(plugin: plugin, base: base)
            return ShellLaunch(environment: entries.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }, notice: nil)
        } catch {
            return ShellLaunch(environment: [], notice: "Could not set up the shell integration, so claude runs without activity capture. Folder: \(directory.path). \(error.localizedDescription)")
        }
    }
}
