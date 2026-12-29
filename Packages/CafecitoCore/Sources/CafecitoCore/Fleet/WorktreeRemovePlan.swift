import Foundation

public enum WorktreeRemoveRefusal: Error, Equatable, Sendable {
    case isMain, isBare, hasOpenTabs(titles: [String]), isLocked(reason: String?)
    case writeInProgress, statusUnknown, folderMissing, operationInProgress(String), stale

    public var message: String {
        switch self {
        case .isMain: "The main worktree cannot be removed."
        case .isBare: "A bare repository cannot be removed."
        case let .hasOpenTabs(titles):
            "\(titles.count) \(titles.count == 1 ? "tab is" : "tabs are") open here, close them first: " + titles.prefix(3).joined(separator: ", ") + (titles.count > 3 ? " and \(titles.count - 3) more" : "")
        case let .isLocked(reason):
            "Git refuses to remove a locked worktree." + (reason.map { " Reason: \($0)." } ?? "") + " Unlock is not available in Cafecito yet. Run git worktree unlock in a terminal."
        case .writeInProgress: "A write is in progress. Wait for it to finish."
        case .statusUnknown: "The worktree status is unknown, refresh first."
        case .folderMissing: "The worktree folder is missing, use Prune."
        case let .operationInProgress(operation): "A \(operation) is in progress. Finish or abort it first."
        case .stale: "The worktree changed, refresh and try again."
        }
    }
}

public struct WorktreeRemoveSnapshot: Equatable, Sendable {
    public let dirty: DirtyCounts
    public let files: [String]
    public let operation: String?
    /// Ignored items are deleted by a plain remove too (.env, build output), so they are shown and compared.
    public let ignored: [String]
    /// Set when a detached HEAD commit is on no branch, tag or remote: removing the worktree would orphan it.
    public let unreachableHead: String?
    /// Size and modification time of each changed file, so editing an already-changed file is noticed.
    public let stamps: [String]
    /// Read from git when the snapshot is taken; the card may predate a checkout --detach.
    public let isDetached: Bool

    public init(
        dirty: DirtyCounts, files: [String], operation: String? = nil,
        ignored: [String] = [], unreachableHead: String? = nil, stamps: [String] = [], isDetached: Bool = false,
    ) {
        self.isDetached = isDetached
        self.dirty = dirty
        self.files = Array(Set(files)).sorted()
        self.operation = operation
        self.ignored = Array(Set(ignored)).sorted()
        self.unreachableHead = unreachableHead
        self.stamps = stamps.sorted()
    }
}

public struct WorktreeRemoveConfirmation: Equatable, Sendable {
    public enum Level: Equatable, Sendable { case clean, discard(changeCount: Int) }
    public let level: Level
    public let title: String
    public let message: String
    public let confirmTitle: String
    public let cancelTitle = "Cancel"
    public let isDestructiveDefault = false
    private let folderName: String

    public var requiresTypedName: Bool { level != .clean || extraWarning }
    private let extraWarning: Bool
    public var typedNamePrompt: String { "Type \(folderName) to confirm" }

    public func accepts(typedName: String) -> Bool {
        let trimmed = typedName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed == folderName
    }

    init(worktree: Worktree, snapshot: WorktreeRemoveSnapshot) {
        folderName = worktree.folderName
        let dirty = snapshot.dirty
        title = "Remove \(folderName)?"
        var base = snapshot.isDetached
            ? "This deletes the folder at \(worktree.path). It is not on a branch, so there is no branch to keep."
            : "This deletes the folder at \(worktree.path) and keeps the branch. Cafecito offers no branch deletion."
        if !snapshot.ignored.isEmpty {
            let names = snapshot.ignored
            base += "\nIgnored files and folders are deleted too (\(names.count)): "
                + names.prefix(10).joined(separator: ", ") + (names.count > 10 ? " and \(names.count - 10) more" : "") + "."
        }
        if let head = snapshot.unreachableHead {
            base += "\nThe commit \(head) is not on any branch, tag or remote. Removing this worktree can lose it for good, because the worktree's own reflog is deleted with it."
        }
        extraWarning = !snapshot.ignored.isEmpty || snapshot.unreachableHead != nil
        if dirty.isClean {
            level = .clean
            confirmTitle = "Remove"
            message = base
        } else {
            level = .discard(changeCount: dirty.changed)
            confirmTitle = "Remove and discard \(dirty.changed) uncommitted \(dirty.changed == 1 ? "change" : "changes")"
            let files = snapshot.files
            let list = files.prefix(10).joined(separator: ", ") + (files.count > 10 ? " and \(files.count - 10) more" : "")
            message = base + "\n\(dirty.staged) staged, \(dirty.unstaged) unstaged, \(dirty.untracked) untracked, \(dirty.conflicted) conflicted.\n" + list + "\nThese changes will be permanently deleted and cannot be undone."
        }
    }
}

public struct WorktreeRemovePlan: Equatable, Sendable {
    public let entry: FleetEntry
    public let isWriteRunning: Bool

    public init(entry: FleetEntry, isWriteRunning: Bool) {
        self.entry = entry
        self.isWriteRunning = isWriteRunning
    }

    public var refusal: WorktreeRemoveRefusal? {
        if entry.isMain { return .isMain }
        if entry.worktree.head == .bare { return .isBare }
        if !entry.tabs.isEmpty { return .hasOpenTabs(titles: entry.tabs.map(\.title)) }
        if entry.worktree.isLocked { return .isLocked(reason: entry.worktree.lockReason) }
        if isWriteRunning { return .writeInProgress }
        if entry.state == .missing || entry.worktree.isPrunable { return .folderMissing }
        if entry.state != .loaded { return .statusUnknown }
        return nil
    }

    public func confirmation(for snapshot: WorktreeRemoveSnapshot) -> Result<WorktreeRemoveConfirmation, WorktreeRemoveRefusal> {
        if let refusal { return .failure(refusal) }
        if let operation = snapshot.operation { return .failure(.operationInProgress(operation)) }
        return .success(WorktreeRemoveConfirmation(worktree: entry.worktree, snapshot: snapshot))
    }

    public func isStale(shown: WorktreeRemoveSnapshot, fresh: WorktreeRemoveSnapshot) -> Bool {
        shown != fresh
    }

    public func arguments(level: WorktreeRemoveConfirmation.Level) -> [String] {
        ["worktree", "remove"] + (level == .clean ? [] : ["--force"]) + ["--", entry.path]
    }
}
