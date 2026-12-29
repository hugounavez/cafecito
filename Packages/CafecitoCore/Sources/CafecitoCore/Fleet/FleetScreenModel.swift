import Foundation

public struct FleetCard: Identifiable, Equatable, Sendable {
    public struct Badge: Equatable, Sendable {
        public let text: String
        public let symbol: String
    }

    public let entry: FleetEntry
    public let branchText: String
    public let dirtyBadges: [Badge]
    public let flags: [Badge]
    public let trackingText: String?
    public let commitText: String?
    public let openTerminalDisabledReason: String?
    public let voiceOver: String

    public var id: String { entry.id }
    public var showsClean: Bool { entry.state == .loaded && entry.dirty?.isClean == true }
    // Loading and missing cards show no tab chips, so keyboard and VoiceOver offer none either.
    public var firstTab: FleetTab? { entry.state == .loading || entry.state == .missing ? nil : entry.tabs.first }
    public var canOpenTerminal: Bool { openTerminalDisabledReason == nil && entry.state != .loading }
}

public struct FleetScreenModel: Equatable, Sendable {
    public enum Content: Equatable, Sendable {
        case message(title: String, detail: String, canRetry: Bool)
        case loading
        case cards([FleetCard])
    }

    public let content: Content
    public let repositoryName: String?
    public let summary: String?
    public let hiddenNote: String?
    public let emptyNote: String?
    public let isRefreshing: Bool

    public var headerVoiceOver: String {
        [repositoryName, summary, hiddenNote].compactMap(\.self).joined(separator: ", ")
    }

    /// Tabs from the load are only a snapshot: titles and agent states are taken from `liveTabs` by id, closed
    /// tabs are dropped, and tabs that are new or changed folder are attributed again.
    public init(
        state: FleetScreenState,
        liveTabs: [FleetTab],
        isRefreshing: Bool,
        now: Date,
        resolve: (String) -> String = FleetScreenModel.lexical,
    ) {
        switch state {
        case .noFolder:
            self = Self.message(
                "No folder", "Open a tab or choose a default folder to see its worktrees.", isRefreshing: isRefreshing,
            )
        case .loading:
            self = Self(content: .loading, repositoryName: nil, summary: nil, hiddenNote: nil, emptyNote: nil, isRefreshing: isRefreshing)
        case .notARepository:
            self = Self.message(
                "Not a Git repository", "The current folder is not inside a Git repository, so there are no worktrees to show.",
                isRefreshing: isRefreshing,
            )
        case let .gitFailed(message):
            self = Self.message("Git could not list the worktrees", message, canRetry: true, isRefreshing: isRefreshing)
        case let .loaded(entries, hiddenCount):
            let placed = Self.merging(liveTabs, into: entries, resolve: resolve)
            let cards = placed.map { Self.card($0, now: now) }
            self = Self(
                content: .cards(cards),
                repositoryName: placed.first { $0.isMain }?.worktree.folderName,
                summary: Self.summary(placed),
                hiddenNote: hiddenCount > 0 ? "\(hiddenCount) more not shown" : nil,
                emptyNote: placed.isEmpty ? "No worktrees found." : placed.count == 1 ? "This repository has only one worktree." : nil,
                isRefreshing: isRefreshing,
            )
        }
    }

    private init(content: Content, repositoryName: String?, summary: String?, hiddenNote: String?, emptyNote: String?, isRefreshing: Bool) {
        self.content = content
        self.repositoryName = repositoryName
        self.summary = summary
        self.hiddenNote = hiddenNote
        self.emptyNote = emptyNote
        self.isRefreshing = isRefreshing
    }

    private static func message(_ title: String, _ detail: String, canRetry: Bool = false, isRefreshing: Bool) -> Self {
        Self(
            content: .message(title: title, detail: detail, canRetry: canRetry),
            repositoryName: nil, summary: nil, hiddenNote: nil, emptyNote: nil, isRefreshing: isRefreshing,
        )
    }

    /// Rendering must not touch the file system (a stale mount would freeze the UI), so symlinks are not resolved here.
    public static func lexical(_ path: String) -> String {
        URL(filePath: path).standardizedFileURL.path
    }

    public static func summary(_ entries: [FleetEntry]) -> String {
        var text = entries.count == 1 ? "1 worktree" : "\(entries.count) worktrees"
        let changed = entries.count { $0.dirty?.isClean == false }
        if changed > 0 { text += ", \(changed) with changes" }
        let loading = entries.count { $0.state == .loading }
        if loading > 0 { text += ", \(loading) loading" }
        return text
    }

    static func merging(_ live: [FleetTab], into entries: [FleetEntry], resolve: (String) -> String) -> [FleetEntry] {
        let liveByID = Dictionary(live.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var known = Set<UUID>()
        var result = entries
        var movedOrNew: [FleetTab] = []
        for index in result.indices {
            result[index].tabs = result[index].tabs.compactMap { tab in
                guard let fresh = liveByID[tab.id], known.insert(tab.id).inserted else { return nil }
                if fresh.directory != tab.directory {
                    movedOrNew.append(fresh)
                    return nil
                }
                return fresh
            }
        }
        movedOrNew += live.filter { !known.contains($0.id) && !movedOrNew.contains($0) }
        guard !movedOrNew.isEmpty else { return result }
        let attributed = FleetPlacement.attribute(tabs: movedOrNew, to: result.map(\.path), resolve: resolve)
        for index in result.indices {
            result[index].tabs += attributed[result[index].path] ?? []
        }
        return result
    }

    static func card(_ entry: FleetEntry, now: Date) -> FleetCard {
        FleetCard(
            entry: entry,
            branchText: branchText(entry),
            dirtyBadges: dirtyBadges(entry.dirty),
            flags: flags(entry),
            trackingText: entry.tracking.map(FleetSummary.tracking),
            commitText: entry.lastCommit.map { "\($0.subject), \(FleetSummary.age(of: $0.date, now: now))" },
            openTerminalDisabledReason: openTerminalDisabledReason(entry),
            voiceOver: FleetSummary.voiceOver(entry, now: now),
        )
    }

    static func branchText(_ entry: FleetEntry) -> String {
        switch entry.worktree.head {
        case let .branch(name): name
        case .detached: "Detached at \(entry.worktree.commit.map { String($0.prefix(7)) } ?? "unknown commit")"
        case .bare: "Bare repository"
        }
    }

    static func dirtyBadges(_ counts: DirtyCounts?) -> [FleetCard.Badge] {
        guard let counts else { return [] }
        return [
            (counts.staged, "staged", "plus.circle"),
            (counts.unstaged, "unstaged", "pencil.circle"),
            (counts.untracked, "untracked", "questionmark.circle"),
            (counts.conflicted, "conflicted", "exclamationmark.triangle"),
        ].filter { $0.0 > 0 }.map { FleetCard.Badge(text: "\($0.0) \($0.1)", symbol: $0.2) }
    }

    static func flags(_ entry: FleetEntry) -> [FleetCard.Badge] {
        var flags: [FleetCard.Badge] = []
        let worktree = entry.worktree
        if worktree.head == .bare { flags.append(.init(text: "Bare", symbol: "externaldrive")) }
        if worktree.isLocked { flags.append(.init(text: reason("Locked", worktree.lockReason), symbol: "lock")) }
        if worktree.isPrunable { flags.append(.init(text: reason("Prunable", worktree.pruneReason), symbol: "scissors")) }
        if entry.state == .missing { flags.append(.init(text: "Folder missing", symbol: "questionmark.folder")) }
        return flags
    }

    private static func reason(_ label: String, _ reason: String?) -> String {
        guard let reason, !reason.isEmpty else { return label }
        return "\(label): \(reason)"
    }

    static func openTerminalDisabledReason(_ entry: FleetEntry) -> String? {
        if entry.worktree.head == .bare { return "Bare repository, no working folder" }
        if entry.state == .missing || entry.worktree.isPrunable { return "The folder is missing" }
        return nil
    }
}
