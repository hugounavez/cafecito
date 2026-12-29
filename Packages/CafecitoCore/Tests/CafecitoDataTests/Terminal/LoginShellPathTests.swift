@testable import CafecitoData
import Foundation
import Testing

struct LoginShellPathTests {
    @Test func `extracts PATH despite invalid UTF-8 in shell output`() {
        var output = Data([0xff])
        output.append(contentsOf: "<<CAFECITO_PATH>>/opt/bin:/usr/bin<<CAFECITO_PATH>>".utf8)
        output.append(0xff)
        #expect(LoginShellPath.extractPath(from: output) == "/opt/bin:/usr/bin")
    }

    @Test func `extracts PATH from noisy shell output`() {
        let output = "Welcome!\n<<CAFECITO_PATH>>/opt/bin:/usr/bin<<CAFECITO_PATH>>\nGoodbye!"
        #expect(LoginShellPath.extractPath(from: output) == "/opt/bin:/usr/bin")
    }

    @Test(arguments: ["Welcome!", "<<CAFECITO_PATH>>/bin"])
    func `missing markers return nil`(output: String) {
        #expect(LoginShellPath.extractPath(from: output) == nil)
    }

    @Test func `uses the login shell path when available`() async {
        let locator = LoginShellPath { shell in
            shell == "/bin/zsh" ? "/opt/bin" : nil
        }
        #expect(await locator.path(shell: "/bin/zsh", fallback: "/bin") == "/opt/bin")
    }

    @Test func `falls back when the runner fails`() async {
        let locator = LoginShellPath { _ in nil }
        #expect(await locator.path(shell: "/bin/zsh") == nil)
        #expect(await locator.path(shell: "/bin/zsh", fallback: "/bin") == "/bin")
    }
}
