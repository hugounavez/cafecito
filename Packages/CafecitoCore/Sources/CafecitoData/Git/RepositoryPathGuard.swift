import CafecitoCore
import Darwin
import Foundation

enum RepositoryPathGuard {
    static func contains(_ path: GitPath, in top: URL) -> Bool {
        let root = top.resolvingSymlinksInPath().path
        let components = path.bytes.split(separator: 47).map { String(decoding: $0, as: UTF8.self) }
        var parent = root
        for component in components.dropLast() {
            parent += "/" + component
            var info = stat()
            if lstat(parent, &info) == 0 {
                guard let resolved = realpath(parent, nil) else { return false }
                defer { free(resolved) }
                parent = String(cString: resolved)
                guard parent == root || parent.hasPrefix(root + "/") else { return false }
            } else if errno != ENOENT {
                return false
            }
        }
        return true
    }

    static func relativePath(_ path: GitPath) -> String {
        String(decoding: path.bytes.last == 47 ? path.bytes.dropLast() : path.bytes[...], as: UTF8.self)
    }

    static func remains(_ path: GitPath, in top: URL) -> Bool {
        // Strip the directory marker so lstat never follows the final symlink.
        let relative = relativePath(path)
        var info = stat()
        return lstat(top.path + "/" + relative, &info) == 0 || errno != ENOENT
    }
}
