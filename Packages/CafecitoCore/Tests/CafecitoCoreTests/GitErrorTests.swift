import CafecitoCore
import Foundation
import Testing

struct GitErrorTests {
    @Test(arguments: [
        (GitError.gitNotInstalled, "Git is not installed."),
        (.notARepository(folder: "/project"), "/project is not a Git repository."),
        (.folderUnavailable(folder: "/project"), "The folder /project is unavailable."),
        (.timedOut(seconds: 10), "Git timed out after 10 seconds."),
        (.failed(status: 128, message: "  fatal: bad revision\n"), "fatal: bad revision"),
        (.failed(status: 1, message: " \n"), "git exited with status 1"),
        (.outputTooLarge(limit: 1000), "Git produced more than 1000 bytes of output."),
        (.outputTooLarge(limit: 16 * 1024 * 1024), "Git produced more than 16 MB of output."),
        (.unexpectedOutput, "Git returned unexpected output."),
        (.cancelled, "The Git request was cancelled."),
    ])
    func `describes every error`(error: GitError, message: String) {
        #expect(error.message == message)
        #expect(error.localizedDescription == message)
    }
}
