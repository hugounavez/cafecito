import Darwin
@testable import CafecitoData
import Foundation
import Testing

@Suite("ProcessTree children")
struct ProcessTreeChildTests {
    @Test func `a process with a running child has a child`() throws {
        let child = Process()
        child.executableURL = URL(filePath: "/bin/sleep")
        child.arguments = ["30"]
        try child.run()
        defer { child.terminate() }

        #expect(ProcessTree.hasChild(below: getpid()))
        #expect(!ProcessTree.hasChild(below: child.processIdentifier))
    }

    @Test func `an unknown process has no child`() {
        #expect(!ProcessTree.hasChild(below: 0))
    }
}
