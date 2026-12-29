import CafecitoCore
import Foundation

public struct RepositoryLocator: Sendable {
    private let git: GitService

    public init(git: GitService) {
        self.git = git
    }

    @concurrent
    public func top(of folder: URL) async -> URL? {
        try? await git.repositoryTop(of: folder)
    }
}

extension FileLinkResolver {
    public static func local(home: String = NSHomeDirectory()) -> FileLinkResolver {
        FileLinkResolver(home: home, canonicalize: realPath, isDirectory: isExistingDirectory)
    }

    /// Resolves symlinks in the longest existing prefix and keeps the rest as written.
    static func realPath(_ path: String) -> String {
        var existing = path
        var rest: [String] = []
        while existing.count > 1 {
            if let resolved = realpath(existing, nil) {
                defer { free(resolved) }
                return ([String(cString: resolved)] + rest.reversed()).joined(separator: "/").replacing("//", with: "/")
            }
            guard let slash = existing.lastIndex(of: "/") else { break }
            rest.append(String(existing[existing.index(after: slash)...]))
            existing = String(existing[..<slash])
            if existing.isEmpty { existing = "/" }
        }
        return path
    }

    static func isExistingDirectory(_ path: String) -> Bool {
        // Does not follow a symlink leaf: Git tracks the link itself.
        (try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType == .typeDirectory
    }
}
