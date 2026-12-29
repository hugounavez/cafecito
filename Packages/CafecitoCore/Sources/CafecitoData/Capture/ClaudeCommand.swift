import Foundation

public enum ClaudeCommand {
    private static let clearLine = "\u{15}"
    private static let enter = "\r"

    public static func terminalInput(isWrapped: Bool, pluginDirectory: URL?) -> String? {
        if isWrapped {
            return "\(clearLine)claude\(enter)"
        }
        guard let pluginDirectory else { return nil }
        let escapedPath = pluginDirectory.path.replacingOccurrences(of: "'", with: "'\\''")
        return "\(clearLine)claude --plugin-dir '\(escapedPath)'\(enter)"
    }
}
