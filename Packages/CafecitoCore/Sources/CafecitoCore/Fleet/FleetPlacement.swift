import Foundation

public enum FleetPlacement {
    /// Last path component; duplicates grow a parent prefix ("a/app", "b/app") until unique.
    public static func displayNames(for paths: [String]) -> [String: String] {
        let components = Dictionary(
            paths.map { ($0, URL(filePath: $0).standardizedFileURL.pathComponents.filter { $0 != "/" }) },
            uniquingKeysWith: { first, _ in first },
        )
        var depth = Dictionary(uniqueKeysWithValues: components.keys.map { ($0, 1) })
        func name(_ path: String) -> String {
            let parts = components[path] ?? []
            let shown = parts.suffix(depth[path] ?? 1)
            return shown.isEmpty ? path : shown.joined(separator: "/")
        }
        while true {
            let groups = Dictionary(grouping: components.keys, by: name)
            let clashing = groups.values.filter { $0.count > 1 }.flatMap(\.self)
                .filter { (depth[$0] ?? 1) < (components[$0]?.count ?? 1) }
            if clashing.isEmpty { break }
            for path in clashing { depth[path, default: 1] += 1 }
        }
        return Dictionary(uniqueKeysWithValues: components.keys.map { ($0, name($0)) })
    }

    /// Each tab belongs to the deepest worktree containing its folder, so a nested worktree's tabs
    /// are not attributed to its parent. Comparison is case-sensitive, like WorktreeStartFolder.
    public static func attribute(
        tabs: [FleetTab],
        to worktreePaths: [String],
        resolve: (String) -> String = WorktreeStartFolder.canonical,
    ) -> [String: [FleetTab]] {
        var result: [String: [FleetTab]] = [:]
        for tab in tabs {
            if let path = WorktreeStartFolder.containing(folder: tab.directory, worktreePaths: worktreePaths, resolve: resolve) {
                result[path, default: []].append(tab)
            }
        }
        return result
    }

    /// Main first, then the current worktree, then by name; ties keep list order.
    public static func sorted(_ entries: [FleetEntry]) -> [FleetEntry] {
        entries.enumerated().sorted { lhs, rhs in
            let (left, right) = (lhs.element, rhs.element)
            if left.isMain != right.isMain { return left.isMain }
            if left.isCurrent != right.isCurrent { return left.isCurrent }
            let order = left.displayName.compare(right.displayName, options: [.caseInsensitive, .numeric])
            return order == .orderedSame ? lhs.offset < rhs.offset : order == .orderedAscending
        }.map(\.element)
    }
}
