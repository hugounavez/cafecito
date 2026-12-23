import CafecitoCore
import Testing

@Suite("TabTitle")
struct TabTitleTests {
    @Test(arguments: ["/tmp/api", "/tmp/api/", "/tmp/api///"])
    func `automatic title is the last path component`(directory: String) {
        #expect(TabTitle.automatic(directory: directory, home: "/Users/hugo") == "api")
    }

    @Test(arguments: ["/Users/hugo", "/Users/hugo/"])
    func `home directory uses a tilde`(directory: String) {
        #expect(TabTitle.automatic(directory: directory, home: "/Users/hugo/") == "~")
    }

    @Test(arguments: ["/", "///"])
    func `root directory uses a slash`(directory: String) {
        #expect(TabTitle.automatic(directory: directory, home: nil) == "/")
    }

    @Test(arguments: [nil, "", "relative", "~/api"] as [String?])
    func `unknown or relative directory uses the fallback`(directory: String?) {
        #expect(TabTitle.automatic(directory: directory, home: nil) == TabTitle.fallback)
    }

    @Test func `a custom name is trimmed`() {
        #expect(TabTitle.customName(from: "  api server\n") == "api server")
    }

    @Test(arguments: ["", " \n\t"])
    func `blank input clears the custom name`(input: String) {
        #expect(TabTitle.customName(from: input) == nil)
    }

    @Test func `display prefers the custom name when present`() {
        #expect(TabTitle.display(customName: "api", automatic: "~") == "api")
        #expect(TabTitle.display(customName: nil, automatic: "~") == "~")
    }

    @Test(arguments: ["", " \n", "tab 3", " tab 123\n", "tab 0"])
    func `legacy blank and default titles become automatic`(name: String) {
        #expect(TabTitle.legacyCustomName(from: name) == nil)
    }

    @Test(arguments: ["api", "tab", "tab 3 api", "tab -3", "Tab 3", "tab  3"])
    func `legacy custom titles are preserved and trimmed`(name: String) {
        #expect(TabTitle.legacyCustomName(from: " \(name)\n") == name)
    }
}
