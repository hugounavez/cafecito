import CafecitoCore
import Foundation

struct GitOperationProbe {
    let git: GitService
    var isStrict = false

    func current(in top: URL) async throws(GitError) -> String? {
        var names = ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge", "rebase-apply"]
        var labels = ["merge", "cherry-pick", "revert", "rebase", "rebase"]
        if isStrict {
            names += ["BISECT_LOG", "sequencer"]
            labels += ["bisect", "cherry-pick or revert sequence"]
        }
        let output = try await git.run(["rev-parse", "--path-format=absolute"] + names.flatMap { ["--git-path", $0] }, in: top)
        var lines = output.standardOutput.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        guard lines.count == names.count, lines.allSatisfy({ $0.hasPrefix("/") }) else { throw GitError.unexpectedOutput }
        for (path, label) in zip(lines, labels) where FileManager.default.fileExists(atPath: path) {
            return label
        }
        return nil
    }
}
