import CafecitoCore
import Darwin
import Foundation

enum DiscardSnapshotter {
    static func capture(plan: DiscardPlan, top: URL, git: GitService) async throws(GitError) -> Result<DiscardSnapshot, DiscardRefusal> {
        var entries: [GitPath: String] = [:]
        var indexEntries: [GitPath: String] = [:]
        if plan.kind == .tracked {
            let paths = plan.rows.map(\.gitPath)
            for start in stride(from: 0, to: paths.count, by: GitWriteRequest.chunkSize) {
                let chunk = Array(paths[start..<min(start + GitWriteRequest.chunkSize, paths.count)])
                let output = try await git.run(["--literal-pathspecs", "ls-files", "-s", "-z", "--"] + chunk.map(\.display), in: top)
                for record in output.standardOutputData.split(separator: 0) {
                    guard let tab = record.firstIndex(of: 9) else { continue }
                    let path = GitPath(bytes: Array(record[record.index(after: tab)...]))
                    indexEntries[path, default: ""] += record.base64EncodedString() + ";"
                }
            }
        }
        for row in plan.rows {
            let path = row.gitPath
            guard RepositoryPathGuard.contains(path, in: top) else { return .failure(.unsafePath(path)) }
            let filename = top.path + "/" + RepositoryPathGuard.relativePath(path)
            var info = stat()
            let exists = lstat(filename, &info) == 0
            guard exists || errno == ENOENT else { return .failure(.unsafePath(path)) }
            let directory = exists && (info.st_mode & mode_t(S_IFMT)) == mode_t(S_IFDIR)
            if plan.kind == .tracked && directory { return .failure(.unsafePath(path)) }
            var identity = exists ? describe(info) : "missing"
            if plan.kind == .untracked && path.bytes.last == 47 {
                guard directory else { return .failure(.stale) }
                switch manifest(at: filename, path: path) {
                case .success(let manifest): identity += "\n" + manifest
                case .failure(let refusal): return .failure(refusal)
                }
            }
            if plan.kind == .tracked {
                identity += "\n" + (indexEntries[path] ?? "")
            }
            entries[path] = identity
        }
        return .success(DiscardSnapshot(repository: top.resolvingSymlinksInPath().path, entries: entries))
    }

    private static func describe(_ info: stat) -> String {
        "\(info.st_mode):\(info.st_size):\(info.st_mtimespec.tv_sec):\(info.st_mtimespec.tv_nsec):\(info.st_ctimespec.tv_sec):\(info.st_ctimespec.tv_nsec):\(info.st_ino)"
    }

    private static func manifest(at root: String, path: GitPath) -> Result<String, DiscardRefusal> {
        var failed = false
        let rootURL = URL(filePath: root, directoryHint: .isDirectory)
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL, includingPropertiesForKeys: nil, errorHandler: { _, _ in
                failed = true
                return false
            },
        ) else {
            return .failure(.unsafePath(path))
        }
        var entries: [(name: Data, identity: String)] = []
        for case let url as URL in enumerator {
            let name = Data(url.path.utf8.dropFirst(root.utf8.count + 1))
            guard entries.count < 20_000 else { return .failure(.tooLargeToVerify(path)) }
            var info = stat()
            guard lstat(url.path, &info) == 0 else { return .failure(.unsafePath(path)) }
            if (info.st_mode & mode_t(S_IFMT)) != mode_t(S_IFDIR) { enumerator.skipDescendants() }
            entries.append((name, describe(info)))
        }
        guard !failed else { return .failure(.unsafePath(path)) }
        return .success(entries.sorted { $0.name.lexicographicallyPrecedes($1.name) }
            .map { $0.name.base64EncodedString() + ":" + $0.identity }
            .joined(separator: "\n"))
    }
}
