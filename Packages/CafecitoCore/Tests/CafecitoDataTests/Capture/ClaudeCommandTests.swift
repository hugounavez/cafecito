import CafecitoData
import Foundation
import Testing

@Suite("Claude command")
struct ClaudeCommandTests {
    @Test("Wrapped shells use the wrapper even without a plugin directory")
    func wrapped() {
        #expect(ClaudeCommand.terminalInput(isWrapped: true, pluginDirectory: nil) == "\u{15}claude\r")
    }

    @Test("Unwrapped shells quote the plugin path")
    func unwrapped() {
        let plugin = URL(filePath: "/Applications/My App/O'Brien/claude-code", directoryHint: .isDirectory)
        #expect(ClaudeCommand.terminalInput(isWrapped: false, pluginDirectory: plugin) ==
            "\u{15}claude --plugin-dir '/Applications/My App/O'\\''Brien/claude-code'\r")
    }

    @Test("Unwrapped shells require a plugin directory")
    func missingPlugin() {
        #expect(ClaudeCommand.terminalInput(isWrapped: false, pluginDirectory: nil) == nil)
    }

    @Test("Wrapped shells ignore the plugin directory")
    func wrappedIgnoresPlugin() {
        let plugin = URL(filePath: "/plugin", directoryHint: .isDirectory)
        #expect(ClaudeCommand.terminalInput(isWrapped: true, pluginDirectory: plugin) == "\u{15}claude\r")
    }
}
