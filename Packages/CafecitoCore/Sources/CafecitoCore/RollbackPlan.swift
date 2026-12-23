public enum RollbackHead: Equatable, Sendable {
    case unborn
    case detached
    case branch(name: String, commit: String)
}

public enum RollbackRefusal: Error, Equatable, Sendable {
    case unbornHead
    case detachedHead
    case checkpointMissing
    case operationInProgress(String)
    case uncommittedChanges(count: Int, breakdown: String, files: [String])
    case unreadableStatus(count: Int)
    case notAncestor
    case alreadyAtCheckpoint
    case folderBusy

    public var message: String {
        switch self {
        case .unbornHead: "There are no commits yet, so there is nothing to roll back."
        case .detachedHead: "HEAD is detached. Switch to a branch first; rolling back a detached HEAD would lose your position."
        case .checkpointMissing: "This checkpoint no longer points to a commit. Refresh the list."
        case let .operationInProgress(name): "A \(name) is in progress. Finish or abort it before rolling back."
        case let .uncommittedChanges(count, breakdown, files):
            "You have \(count) uncommitted \(count == 1 ? "change" : "changes")\(breakdown.isEmpty ? "" : " (\(breakdown))"). "
                + "Commit, stash, or discard \(count == 1 ? "it" : "them") first; rollback would delete \(count == 1 ? "it" : "them")."
                + (files.isEmpty ? "" : " Files: " + files.joined(separator: ", ") + ".")
        case let .unreadableStatus(count):
            "\(count) \(count == 1 ? "entry" : "entries") in the working tree could not be read, so rollback cannot prove it is safe."
        case .notAncestor: "This checkpoint is not in the current branch's history. Rollback only moves backwards along this branch."
        case .alreadyAtCheckpoint: "Already at this checkpoint."
        case .folderBusy: "The checkpoint list or the Git status is still loading."
        }
    }
}

public struct RollbackInputs: Equatable, Sendable {
    public var head: RollbackHead
    public var operation: String?
    public var changes: ChangesModel
    public var checkpointLabel: String
    public var checkpointCommit: String?
    public var headCommit: String?
    public var isAncestorOfHead: Bool
    public var commitsToRemove: Int
    public var subjects: [String]
    public var safetyTagName: String

    public init(
        head: RollbackHead, operation: String? = nil, changes: ChangesModel, checkpointLabel: String,
        checkpointCommit: String?, headCommit: String?, isAncestorOfHead: Bool, commitsToRemove: Int,
        subjects: [String] = [], safetyTagName: String,
    ) {
        self.head = head
        self.operation = operation
        self.changes = changes
        self.checkpointLabel = checkpointLabel
        self.checkpointCommit = checkpointCommit
        self.headCommit = headCommit
        self.isAncestorOfHead = isAncestorOfHead
        self.commitsToRemove = commitsToRemove
        self.subjects = subjects
        self.safetyTagName = safetyTagName
    }
}

public struct RollbackPlan: Equatable, Sendable {
    public static let sampleFileCount = 3
    public static let subjectLimit = 20

    public let branch: String
    public let headCommit: String
    public let checkpointCommit: String
    public let checkpointLabel: String
    public let commitsToRemove: Int
    public let subjects: [String]
    public let safetyTagName: String

    public var shortCheckpoint: String { String(checkpointCommit.prefix(7)) }

    public static func decide(_ inputs: RollbackInputs) -> Result<RollbackPlan, RollbackRefusal> {
        let branch: String
        let headCommit: String
        switch inputs.head {
        case .unborn: return .failure(.unbornHead)
        case .detached: return .failure(.detachedHead)
        case let .branch(name, commit): (branch, headCommit) = (name, commit)
        }
        guard let checkpointCommit = inputs.checkpointCommit else { return .failure(.checkpointMissing) }
        if let operation = inputs.operation { return .failure(.operationInProgress(operation)) }
        if inputs.changes.warningCount > 0 { return .failure(.unreadableStatus(count: inputs.changes.warningCount)) }
        if !inputs.changes.isEmpty { return .failure(dirty(inputs.changes)) }
        if checkpointCommit == headCommit { return .failure(.alreadyAtCheckpoint) }
        guard inputs.isAncestorOfHead, inputs.commitsToRemove > 0 else { return .failure(.notAncestor) }
        return .success(RollbackPlan(
            branch: branch, headCommit: headCommit, checkpointCommit: checkpointCommit,
            checkpointLabel: inputs.checkpointLabel, commitsToRemove: inputs.commitsToRemove,
            subjects: Array(inputs.subjects.prefix(subjectLimit)), safetyTagName: inputs.safetyTagName,
        ))
    }

    public static func availability(of checkpoint: Checkpoint, uncommittedCount: Int?) -> RollbackRefusal? {
        guard let uncommittedCount else { return .folderBusy }
        guard checkpoint.isAncestorOfHead else { return .notAncestor }
        if checkpoint.commitsAhead == 0 { return .alreadyAtCheckpoint }
        if uncommittedCount > 0 {
            return .uncommittedChanges(count: uncommittedCount, breakdown: "", files: [])
        }
        return nil
    }

    public func isSameOperation(as other: RollbackPlan) -> Bool {
        branch == other.branch && headCommit == other.headCommit && checkpointCommit == other.checkpointCommit
            && commitsToRemove == other.commitsToRemove
    }

    private static func dirty(_ model: ChangesModel) -> RollbackRefusal {
        let parts = model.sections.map { section in
            "\(section.totalCount) \(section.section == .unstaged ? "modified" : section.section == .conflicts ? "conflicted" : section.section.rawValue)"
        }
        var seen: Set<String> = []
        let names = model.sections.flatMap(\.rows).map(\.displayPath).filter { seen.insert($0).inserted }
        return .uncommittedChanges(
            count: model.totalCount,
            breakdown: parts.joined(separator: ", "),
            files: Array(names.prefix(sampleFileCount)) + (names.count > sampleFileCount ? ["and \(names.count - sampleFileCount) more"] : []),
        )
    }
}
