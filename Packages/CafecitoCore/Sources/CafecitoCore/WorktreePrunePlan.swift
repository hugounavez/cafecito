import Foundation

public struct WorktreePruneItem: Equatable, Sendable {
    public let name: String
    public let reason: String

    public init(name: String, reason: String) {
        self.name = name
        self.reason = reason
    }
}

public struct WorktreePruneListing: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case nothing, items([WorktreePruneItem]), unparsed(String)
    }

    public let kind: Kind

    public init(kind: Kind) {
        self.kind = kind
    }
}

public struct WorktreePruneConfirmation: Equatable, Sendable {
    public let title: String
    public let message: String
    public let confirmTitle = "Prune"
    public let cancelTitle = "Cancel"
}

public enum WorktreePrunePlan {
    public static func parse(output: String) -> WorktreePruneListing {
        let raw = output.trimmingCharacters(in: .whitespacesAndNewlines)
        var items: [WorktreePruneItem] = []
        for line in raw.components(separatedBy: .newlines) {
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            guard line.hasPrefix("Removing ") else { return .init(kind: .unparsed(raw)) }
            let fields = line.dropFirst("Removing ".count).split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard let name = fields.first, !name.isEmpty else { return .init(kind: .unparsed(raw)) }
            let reason = fields.count == 2 ? fields[1].trimmingCharacters(in: .whitespaces) : ""
            items.append(.init(name: String(name), reason: reason))
        }
        return .init(kind: items.isEmpty ? .nothing : .items(items))
    }

    public static func canPrune(entries: [FleetEntry]) -> Bool {
        entries.contains { $0.worktree.isPrunable || $0.state == .missing }
    }

    public static func confirmation(for listing: WorktreePruneListing) -> WorktreePruneConfirmation {
        let explanation = "Prune removes only Git's administrative records for folders that no longer exist (including their staging data and reflog); it never deletes folders with content. Locked worktrees are never pruned by git."
        switch listing.kind {
        case .nothing: return .init(title: "Nothing to prune", message: explanation)
        case .items(let items):
            let list = items.map { $0.reason.isEmpty ? $0.name : "\($0.name): \($0.reason)" }.joined(separator: "\n")
            return .init(title: "Prune \(items.count) stale worktree \(items.count == 1 ? "record" : "records")?", message: list + "\n" + explanation)
        case .unparsed(let raw): return .init(title: "Prune stale worktree records?", message: raw + "\n" + explanation)
        }
    }

    public static func arguments(dryRun: Bool) -> [String] {
        ["worktree", "prune", "--verbose"] + (dryRun ? ["--dry-run"] : [])
    }

    public static func summary(of listing: WorktreePruneListing) -> String {
        switch listing.kind {
        case .nothing: "Nothing was pruned."
        case .items(let items): "Pruned \(items.count) stale worktree \(items.count == 1 ? "record" : "records")."
        case .unparsed(let raw): raw
        }
    }
}
