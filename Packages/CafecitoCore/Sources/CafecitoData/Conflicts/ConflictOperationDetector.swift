import CafecitoCore
import Darwin
import Foundation

struct ConflictOperationDetector {
    let git: GitService

    func sides(in top: URL) async throws(GitError) -> ConflictSides {
        let symbolic = try await git.run(["symbolic-ref", "--short", "-q", "HEAD"], in: top, allowedStatuses: [0, 1])
        let head: String
        if symbolic.status == 0 {
            head = symbolic.standardOutput.trimmingCharacters(in: .newlines)
        } else {
            let detached = try await git.run(["rev-parse", "--short", "HEAD"], in: top, allowedStatuses: [0, 1, 128])
            head = detached.status == 0 ? detached.standardOutput.trimmingCharacters(in: .newlines) : "HEAD"
        }
        return try await ConflictSides.make(operation: operation(in: top), head: head.isEmpty ? "HEAD" : head)
    }

    private func operation(in top: URL) async throws(GitError) -> ConflictOperation {
        let names = ["MERGE_HEAD", "MERGE_MSG", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge", "rebase-apply"]
        let output = try await git.run(["rev-parse", "--path-format=absolute"] + names.flatMap { ["--git-path", $0] }, in: top)
        var lines = output.standardOutput.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        guard lines.count == names.count, lines.allSatisfy({ $0.hasPrefix("/") }) else { return .unknown }
        for directory in lines[4 ... 5] {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            if FileManager.default.fileExists(atPath: directory + "/applying") { return .unknown }
            if let onto = sha(at: directory + "/onto") {
                let branch = smallFile(directory + "/head-name").flatMap(RebaseHeadName.branch)
                return try await .rebase(onto: name(for: onto, in: top), branch: branch)
            }
        }
        if let merge = sha(at: lines[0]) {
            if let incoming = smallFile(lines[1]).flatMap(MergeMessage.incomingName) {
                return .merge(incoming: incoming)
            }
            return try await .merge(incoming: name(for: merge, in: top))
        }
        if let pick = sha(at: lines[2]) { return .cherryPick(commit: String(pick.prefix(7))) }
        if let revert = sha(at: lines[3]) { return .revert(commit: String(revert.prefix(7))) }
        // Stash apply/pop leave no operation head; a stash ref is only a heuristic.
        let stash = try await git.run(["rev-parse", "-q", "--verify", "refs/stash"], in: top, allowedStatuses: [0, 1])
        return stash.status == 0 ? .stash : .unknown
    }

    private func name(for sha: String, in top: URL) async throws(GitError) -> String {
        let output = try await git.run(["name-rev", "--name-only", "--no-undefined", sha], in: top, allowedStatuses: [0, 1, 128])
        let name = output.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        return output.status == 0 && !name.isEmpty ? name : String(sha.prefix(7))
    }

    private func sha(at path: String) -> String? {
        guard let first = smallFile(path)?.split(whereSeparator: \.isWhitespace).first,
              [40, 64].contains(first.count), first.allSatisfy(\.isHexDigit) else { return nil }
        return String(first)
    }

    private func smallFile(_ path: String) -> String? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }

        var buffer = [UInt8](repeating: 0, count: 8193)
        var total = 0
        while total < buffer.count {
            let count = buffer.withUnsafeMutableBytes {
                Darwin.read(fd, $0.baseAddress?.advanced(by: total), $0.count - total)
            }
            if count == 0 { return String(decoding: buffer.prefix(total), as: UTF8.self) }
            if count < 0 {
                if errno == EINTR { continue }
                return nil
            }
            total += count
        }
        return nil
    }
}
