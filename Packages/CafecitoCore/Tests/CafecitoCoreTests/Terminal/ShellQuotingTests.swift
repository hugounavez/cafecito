import CafecitoCore
import Foundation
import Testing

struct ShellQuotingTests {
    @Test(arguments: [
        ("/tmp/plain", "'/tmp/plain'"),
        ("/tmp/with space", "'/tmp/with space'"),
        ("it's", "'it'\\''s'"),
        ("'a'b'", "''\\''a'\\''b'\\'''"),
        ("a\"b", "'a\"b'"),
        ("$HOME", "'$HOME'"),
        ("`pwd`", "'`pwd`'"),
        ("a\nb", "'a\nb'"),
        ("a\tb", "'a\tb'"),
        ("café ☕️", "'café ☕️'"),
        ("-option", "'-option'"),
        ("", "''"),
        ("a\\b", "'a\\b'"),
        ("*?[", "'*?['"),
        ("; & |", "'; & |'"),
    ])
    func `quotes every path literally`(path: String, expected: String) {
        #expect(ShellQuoting.quote(path) == expected)
    }

    @Test func `joins paths with single spaces`() {
        #expect(ShellQuoting.quoteAll(["a b", "c'd", ""]) == "'a b' 'c'\\''d' ''")
    }

    @Test func `joins a long list without trailing whitespace`() {
        let paths = (0 ..< 5000).map { "/tmp/file\($0)" }
        let joined = ShellQuoting.quoteAll(paths)
        #expect(joined.split(separator: " ").count == 5000)
        #expect(!joined.hasSuffix(" "))
        #expect(!joined.hasSuffix("\n"))
        #expect(joined == paths.map { "'\($0)'" }.joined(separator: " "))
    }

    @Test func `joining an empty list returns an empty string`() {
        #expect(ShellQuoting.quoteAll([]) == "")
    }

    @Test func `keeps file paths in order and drops web URLs`() throws {
        let web = try #require(URL(string: "http://example.com/file"))
        let first = URL(fileURLWithPath: "/tmp/a b")
        let second = URL(fileURLWithPath: "/tmp/café")
        #expect(ShellQuoting.filePaths(from: [first, web, second]) == ["/tmp/a b", "/tmp/café"])
        #expect(ShellQuoting.filePaths(from: [web]).isEmpty)
        #expect(ShellQuoting.filePaths(from: []).isEmpty)
    }

    @Test func `decodes percent-encoded file URLs to plain paths`() throws {
        let url = try #require(URL(string: "file:///tmp/a%20b%27c"))
        #expect(ShellQuoting.filePaths(from: [url]) == ["/tmp/a b'c"])
    }

    @Test(arguments: [
        "",
        "/tmp/ordinary path",
        "'a'b'",
        "spaces \"quotes\" and 'quotes'",
        "$HOME `pwd` $(pwd)",
        "line one\nline two\tend",
        "café ☕️",
        "-option",
        "back\\slash *?[ ; & |",
    ])
    func `round trips through the shell`(path: String) throws {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "printf %s \(ShellQuoting.quote(path))"]
        process.standardOutput = output

        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        #expect(process.terminationStatus == 0)
        #expect(String(decoding: data, as: UTF8.self) == path)
    }

    @Test(arguments: ["/bin/zsh", "/bin/bash"].filter { FileManager.default.isExecutableFile(atPath: $0) })
    func `round trips through zsh and bash`(shell: String) throws {
        let path = "a 'b' \"c\" $d `e`"
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-c", "printf %s \(ShellQuoting.quote(path))"]
        process.standardOutput = output

        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        #expect(process.terminationStatus == 0)
        #expect(String(decoding: data, as: UTF8.self) == path)
    }
}
