import Foundation

public struct WorktreeAddInput: Equatable, Sendable {
    public enum Mode: Equatable, Sendable { case newBranch, existingBranch, detached }
    public var mode: Mode
    public var branchName: String
    public var startPoint: String
    public var destination: String

    public init(mode: Mode, branchName: String = "", startPoint: String = "", destination: String) {
        self.mode = mode
        self.branchName = branchName
        self.startPoint = startPoint
        self.destination = destination
    }
}

public enum DestinationKind: Equatable, Sendable {
    case missing, emptyDirectory, nonEmptyDirectory, file, other
}

public struct WorktreeAddFacts: Equatable, Sendable {
    public let existingBranches: Set<String>
    public let branchesCheckedOutElsewhere: Set<String>
    public let worktreePaths: [String]
    public let gitDirectory: String
    public let resolvedDestination: String
    public let destinationKind: DestinationKind
    public let parentExists: Bool
    public let parentIsWritable: Bool
    public let branchNameAccepted: Bool?
    public let commitAccepted: Bool?

    public init(
        existingBranches: Set<String>, branchesCheckedOutElsewhere: Set<String>, worktreePaths: [String],
        gitDirectory: String, resolvedDestination: String, destinationKind: DestinationKind,
        parentExists: Bool, parentIsWritable: Bool, branchNameAccepted: Bool?, commitAccepted: Bool?,
    ) {
        self.existingBranches = existingBranches
        self.branchesCheckedOutElsewhere = branchesCheckedOutElsewhere
        self.worktreePaths = worktreePaths
        self.gitDirectory = gitDirectory
        self.resolvedDestination = resolvedDestination
        self.destinationKind = destinationKind
        self.parentExists = parentExists
        self.parentIsWritable = parentIsWritable
        self.branchNameAccepted = branchNameAccepted
        self.commitAccepted = commitAccepted
    }
}

public enum WorktreeAddProblem: Equatable, Sendable {
    case emptyBranchName, leadingDashBranchName, invalidBranchCharacters, invalidBranchName
    case branchAlreadyExists(String), noBranchChosen, branchCheckedOut(String), branchMissing(String)
    case emptyCommit, leadingDashCommit, invalidCommit
    case emptyDestination, relativeDestination, destinationFile, destinationNonEmpty, destinationOther
    case parentMissing, parentNotWritable, existingWorktree, insideWorktree, insideGitDirectory, containsWorktree

    public var message: String {
        switch self {
        case .emptyBranchName: "Enter a branch name."
        case .leadingDashBranchName: "A branch name cannot start with '-'."
        case .invalidBranchCharacters: "A branch name cannot contain whitespace or control characters."
        case .invalidBranchName: "Git rejected this branch name."
        case .branchAlreadyExists(let name): "The branch \(name) already exists."
        case .noBranchChosen: "Choose an existing branch."
        case .branchCheckedOut(let name): "Git refuses to add \(name) because it is already checked out in a worktree."
        case .branchMissing(let name): "The branch \(name) no longer exists."
        case .emptyCommit: "Enter a commit-ish."
        case .leadingDashCommit: "A commit-ish cannot start with '-'."
        case .invalidCommit: "The start point does not resolve to a commit."
        case .emptyDestination: "Enter a destination."
        case .relativeDestination: "The destination must be an absolute path starting with '/'."
        case .destinationFile: "The destination is a file."
        case .destinationNonEmpty: "The destination is a non-empty directory."
        case .destinationOther: "The destination is not an ordinary directory."
        case .parentMissing: "The parent folder is missing."
        case .parentNotWritable: "The parent folder is not writable."
        case .existingWorktree: "The destination is already a worktree."
        case .insideWorktree: "The destination is inside an existing worktree."
        case .insideGitDirectory: "The destination is inside the repository's git directory."
        case .containsWorktree: "The destination contains an existing worktree."
        }
    }
}

public struct WorktreeAddPlan: Equatable, Sendable {
    public let input: WorktreeAddInput
    public let facts: WorktreeAddFacts

    public init(input: WorktreeAddInput, facts: WorktreeAddFacts) {
        self.input = input
        self.facts = facts
    }

    public static func branchNameProblems(_ name: String) -> [WorktreeAddProblem] {
        if name.isEmpty { return [.emptyBranchName] }
        var problems: [WorktreeAddProblem] = []
        if name.hasPrefix("-") { problems.append(.leadingDashBranchName) }
        if name.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }) {
            problems.append(.invalidBranchCharacters)
        }
        // `check-ref-format --branch` expands @{-1} instead of judging it as a name.
        if name.contains("@{") { problems.append(.invalidBranchName) }
        return problems
    }

    private var needsCommit: Bool {
        input.mode == .detached || (input.mode == .newBranch && !input.startPoint.isEmpty)
    }

    public var problems: [WorktreeAddProblem] {
        var problems: [WorktreeAddProblem] = []
        let name = input.branchName
        switch input.mode {
        case .newBranch:
            problems += Self.branchNameProblems(name)
            if facts.branchNameAccepted == false { problems.append(.invalidBranchName) }
            if facts.existingBranches.contains(name) { problems.append(.branchAlreadyExists(name)) }
        case .existingBranch:
            if name.isEmpty { problems.append(.noBranchChosen) }
            else {
                if !facts.existingBranches.contains(name) { problems.append(.branchMissing(name)) }
                if facts.branchesCheckedOutElsewhere.contains(name) { problems.append(.branchCheckedOut(name)) }
                problems += Self.branchNameProblems(name)
            }
        case .detached: break
        }
        if needsCommit {
            if input.startPoint.isEmpty { problems.append(.emptyCommit) }
            if input.startPoint.hasPrefix("-") { problems.append(.leadingDashCommit) }
            if facts.commitAccepted == false { problems.append(.invalidCommit) }
        }
        guard !input.destination.isEmpty else { return problems + [.emptyDestination] }
        guard input.destination.hasPrefix("/") else { return problems + [.relativeDestination] }
        switch facts.destinationKind {
        case .file: problems.append(.destinationFile)
        case .nonEmptyDirectory: problems.append(.destinationNonEmpty)
        case .other: problems.append(.destinationOther)
        default: break
        }
        if !facts.parentExists { problems.append(.parentMissing) }
        else if !facts.parentIsWritable { problems.append(.parentNotWritable) }
        let path = facts.resolvedDestination
        if facts.worktreePaths.contains(path) { problems.append(.existingWorktree) }
        if facts.worktreePaths.contains(where: { Self.inside(path, $0) }) { problems.append(.insideWorktree) }
        if path == facts.gitDirectory || Self.inside(path, facts.gitDirectory) { problems.append(.insideGitDirectory) }
        if facts.worktreePaths.contains(where: { Self.inside($0, path) }) { problems.append(.containsWorktree) }
        return problems
    }

    private static func inside(_ path: String, _ parent: String) -> Bool {
        path != parent && path.utf8.starts(with: (parent == "/" ? "/" : parent + "/").utf8)
    }

    public var isReady: Bool {
        problems.isEmpty && (input.mode != .newBranch || facts.branchNameAccepted == true)
            && (!needsCommit || facts.commitAccepted == true)
    }

    public var arguments: [String] {
        let path = facts.resolvedDestination
        switch input.mode {
        case .newBranch:
            return ["worktree", "add", "-b", input.branchName, "--", path] + (input.startPoint.isEmpty ? [] : [input.startPoint])
        case .existingBranch:
            return ["worktree", "add", "--", path, input.branchName]
        case .detached:
            return ["worktree", "add", "--detach", "--", path, input.startPoint]
        }
    }

    public var preview: String {
        "git " + arguments.map { word in
            word.range(of: "^[A-Za-z0-9_./-]+$", options: .regularExpression) != nil ? word : ShellQuoting.quote(word)
        }.joined(separator: " ")
    }

    public static func suggestedDestination(repositoryPath: String, branch: String) -> String {
        let repo = URL(filePath: repositoryPath)
        let slug = branch.replacingOccurrences(of: "[^A-Za-z0-9._-]", with: "-", options: .regularExpression)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        return repo.deletingLastPathComponent().appending(path: repo.lastPathComponent + "-" + (slug.isEmpty ? "worktree" : slug)).path
    }
}
