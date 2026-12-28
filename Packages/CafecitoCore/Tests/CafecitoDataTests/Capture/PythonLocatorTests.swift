import CafecitoData
import Foundation
import Testing

struct PythonLocatorTests {
    @Test func `a directory named python3 is not an executable`() async throws {
        try await withTemporaryDirectory { directory in
            let candidate = directory.appending(path: "python3")
            try FileManager.default.createDirectory(at: candidate, withIntermediateDirectories: false)
            #expect(!PythonLocator().isAvailable(path: directory.path))
        }
    }

    @Test func `finds Python on PATH`() {
        let locator = PythonLocator(isExecutable: { $0 == "/opt/bin/python3" }, commandLineToolsInstalled: { false })
        #expect(locator.isAvailable(path: "/bin:/opt/bin"))
        #expect(!locator.isAvailable(path: "/bin:/usr/bin"))
        #expect(!locator.isAvailable(path: ""))
    }

    @Test func `returns the first accepted Python executable`() {
        let locator = PythonLocator(isExecutable: { _ in true }, commandLineToolsInstalled: { false })
        #expect(locator.executable(path: "/usr/bin:/opt/bin:/local/bin") == URL(filePath: "/opt/bin/python3"))
        #expect(locator.executable(path: "/usr/bin") == nil)
    }

    @Test(arguments: [true, false])
    func `the system shim needs developer tools`(installed: Bool) {
        let locator = PythonLocator(isExecutable: { $0 == "/usr/bin/python3" }, commandLineToolsInstalled: { installed })
        #expect(locator.isAvailable(path: "/usr/bin") == installed)
    }

    @Test func `ignores empty PATH entries`() {
        let locator = PythonLocator(isExecutable: { _ in true }, commandLineToolsInstalled: { true })
        #expect(!locator.isAvailable(path: "::"))
    }
}
