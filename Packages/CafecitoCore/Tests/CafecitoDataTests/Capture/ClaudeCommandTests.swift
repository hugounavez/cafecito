import CafecitoData
import Foundation
import Testing

@Suite("Claude command")
struct ClaudeCommandTests {
    @Test
    func `Wrapped shells use the wrapper even without a plugin directory`() {
        #expect(ClaudeCommand.terminalInput(isWrapped: true, pluginDirectory: nil) == "\u{15}claude\r")
    }

    @Test
    func `Unwrapped shells quote the plugin path`() {
        let plugin = URL(filePath: "/Applications/My App/O'Brien/claude-code", directoryHint: .isDirectory)
        #expect(ClaudeCommand.terminalInput(isWrapped: false, pluginDirectory: plugin) ==
            "\u{15}claude --plugin-dir '/Applications/My App/O'\\''Brien/claude-code'\r")
    }

    @Test
    func `Unwrapped shells require a plugin directory`() {
        #expect(ClaudeCommand.terminalInput(isWrapped: false, pluginDirectory: nil) == nil)
    }

    @Test
    func `Wrapped shells ignore the plugin directory`() {
        let plugin = URL(filePath: "/plugin", directoryHint: .isDirectory)
        #expect(ClaudeCommand.terminalInput(isWrapped: true, pluginDirectory: plugin) == "\u{15}claude\r")
    }
}
