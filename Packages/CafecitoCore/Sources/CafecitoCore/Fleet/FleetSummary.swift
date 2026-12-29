import Foundation

public enum FleetSummary {
    public static func changes(_ counts: DirtyCounts) -> String {
        counts.isClean ? "clean" : counts.changed == 1 ? "1 change" : "\(counts.changed) changes"
    }

    public static func tracking(_ tracking: Tracking) -> String {
        var parts: [String] = []
        if tracking.ahead > 0 { parts.append("\(tracking.ahead) ahead") }
        if tracking.behind > 0 { parts.append("\(tracking.behind) behind") }
        return parts.isEmpty ? "up to date" : parts.joined(separator: ", ")
    }

    public static func age(of date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        let units = [(31_536_000, "year"), (2_592_000, "month"), (604_800, "week"), (86_400, "day"), (3600, "hour"), (60, "minute")]
        for (size, name) in units where seconds >= size {
            let count = seconds / size
            return "\(count) \(name)\(count == 1 ? "" : "s") ago"
        }
        return "just now"
    }

    public static func voiceOver(_ entry: FleetEntry, now: Date) -> String {
        var parts = [entry.displayName]
        if entry.isMain { parts.append("main worktree") }
        if entry.isCurrent { parts.append("current") }
        parts.append(entry.worktree.head == .bare ? "bare repository" : "on \(entry.headLabel)")
        if entry.worktree.isLocked { parts.append(entry.worktree.lockReason.map { "locked, \($0)" } ?? "locked") }
        if entry.worktree.isPrunable { parts.append(entry.worktree.pruneReason.map { "prunable, \($0)" } ?? "prunable") }
        switch entry.state {
        case .loading: parts.append("loading")
        case .missing: parts.append("folder is missing")
        case let .failed(message): parts.append("could not be read, \(message)")
        case .loaded:
            if let dirty = entry.dirty {
                parts.append(changes(dirty))
                if dirty.conflicted > 0 { parts.append("\(dirty.conflicted) conflicted") }
            }
            if let tracking = entry.tracking { parts.append(Self.tracking(tracking)) }
            if let commit = entry.lastCommit { parts.append("last commit \(commit.subject), \(age(of: commit.date, now: now))") }
        }
        if !entry.tabs.isEmpty {
            parts.append(entry.tabs.count == 1 ? "1 tab open" : "\(entry.tabs.count) tabs open")
            let waiting = entry.tabs.count { $0.agent?.needsAttention == true }
            let working = entry.tabs.count { $0.agent == .working }
            if working > 0 { parts.append(working == 1 ? "1 agent working" : "\(working) agents working") }
            if waiting > 0 { parts.append(waiting == 1 ? "1 agent needs attention" : "\(waiting) agents need attention") }
        }
        return parts.joined(separator: ", ")
    }
}
