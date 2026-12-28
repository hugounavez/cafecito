import Foundation

public enum ChangedFileLink: Equatable, Sendable {
    case inRepository(path: GitPath, fileName: String)
    case outsideRepository
    case notInCurrentRepository
    case directory
    case unusable

    public var tooltip: String? {
        switch self {
        case .inRepository: "Open the diff of this file"
        case .outsideRepository: "Outside this repository"
        case .notInCurrentRepository: "Not in the current repository"
        case .directory, .unusable: nil
        }
    }
}

// Paths are made absolute and cleaned lexically (`.`, `..`, repeated and trailing slashes), then only the
// parent directory is resolved through symlinks (via `canonicalize`). The last component stays literal
// because Git tracks a symlink itself, not what it points to.
public struct FileLinkResolver: Sendable {
    public static let maxPathBytes = 4096

    private let canonicalize: @Sendable (String) -> String
    private let isDirectory: @Sendable (String) -> Bool
    private let home: String?

    public init(
        home: String? = nil,
        canonicalize: @escaping @Sendable (String) -> String = { $0 },
        isDirectory: @escaping @Sendable (String) -> Bool = { _ in false },
    ) {
        self.home = home
        self.canonicalize = canonicalize
        self.isDirectory = isDirectory
    }

    public func link(for rawPath: String, tabDirectory: String?, repositoryTop: String?) -> ChangedFileLink {
        guard !rawPath.isEmpty, rawPath.utf8.count <= Self.maxPathBytes, !rawPath.utf8.contains(0) else { return .unusable }
        guard let absolute = absolutePath(rawPath, tabDirectory: tabDirectory) else { return .unusable }
        let components = normalized(absolute)
        guard let top = repositoryTop else { return .notInCurrentRepository }
        guard let leaf = components.last, !rawPath.hasSuffix("/"), !rawPath.hasSuffix("/."), !rawPath.hasSuffix("/..") else {
            return .directory
        }
        let parent = canonicalize("/" + components.dropLast().joined(separator: "/"))
        let topComponents = Self.normalized(canonicalize(top))
        let full = Self.normalized(parent) + [leaf]
        guard let relative = Self.relative(full, to: topComponents) else { return .outsideRepository }
        guard !relative.isEmpty else { return .directory }
        if isDirectory("/" + full.joined(separator: "/")) { return .directory }
        return .inRepository(path: GitPath(relative.joined(separator: "/")), fileName: leaf)
    }

    private func absolutePath(_ path: String, tabDirectory: String?) -> String? {
        if path == "~" || path.hasPrefix("~/") {
            guard let home else { return nil }
            return home + path.dropFirst()
        }
        if path.hasPrefix("/") { return path }
        guard let tabDirectory, tabDirectory.hasPrefix("/") else { return nil }
        return tabDirectory + "/" + path
    }

    // `..` follows the real folder when an earlier part is a symlink, so the prefix is resolved before it is dropped.
    private func normalized(_ path: String) -> [String] {
        var result: [String] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." { continue }
            if part == ".." {
                if !result.isEmpty { result = Self.normalized(canonicalize("/" + result.joined(separator: "/"))).dropLast() }
            } else {
                result.append(String(part))
            }
        }
        return result
    }

    static func normalized(_ path: String) -> [String] {
        var result: [String] = []
        for part in path.split(separator: "/", omittingEmptySubsequences: true) {
            if part == "." { continue }
            if part == ".." {
                _ = result.popLast()
            } else {
                result.append(String(part))
            }
        }
        return result
    }

    // Exact match first; the case-insensitive fallback covers the default macOS file system.
    private static func relative(_ path: [String], to top: [String]) -> [String]? {
        guard path.count >= top.count else { return nil }
        if Array(path.prefix(top.count)) == top { return Array(path.dropFirst(top.count)) }
        let folded = { (parts: [String]) in parts.map { $0.precomposedStringWithCanonicalMapping.lowercased() } }
        guard folded(Array(path.prefix(top.count))) == folded(top) else { return nil }
        return Array(path.dropFirst(top.count))
    }
}
