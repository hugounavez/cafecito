import CafecitoCore
import Testing

struct WorktreeAddPlanTests {
    private func plan(
        mode: WorktreeAddInput.Mode = .newBranch, name: String = "topic", start: String = "",
        path: String = "/repos/topic", kind: DestinationKind = .missing, parent: Bool = true,
        writable: Bool = true, branch: Bool? = true, commit: Bool? = true,
    ) -> WorktreeAddPlan {
        WorktreeAddPlan(
            input: .init(mode: mode, branchName: name, startPoint: start, destination: path),
            facts: .init(
                existingBranches: ["main", "existing"], branchesCheckedOutElsewhere: ["main"],
                worktreePaths: ["/repos/main"], gitDirectory: "/repos/main/.git",
                resolvedDestination: path, destinationKind: kind, parentExists: parent,
                parentIsWritable: writable, branchNameAccepted: branch, commitAccepted: commit,
            ),
        )
    }

    @Test func validation() {
        #expect(plan(name: "").problems == [.emptyBranchName])
        #expect(plan(name: "-x").problems == [.leadingDashBranchName])
        #expect(plan(name: "@{-1}").problems == [.invalidBranchName])
        #expect(plan(name: "a b").problems == [.invalidBranchCharacters])
        #expect(plan(branch: false).problems == [.invalidBranchName])
        #expect(plan(name: "main").problems == [.branchAlreadyExists("main")])
        #expect(plan(mode: .existingBranch, name: "").problems == [.noBranchChosen])
        #expect(plan(mode: .existingBranch, name: "main").problems == [.branchCheckedOut("main")])
        #expect(plan(mode: .detached).problems == [.emptyCommit])
        #expect(plan(mode: .detached, start: "-x").problems == [.leadingDashCommit])
        #expect(plan(start: "bad", commit: false).problems == [.invalidCommit])
        #expect(plan(path: "").problems == [.emptyDestination])
        #expect(plan(path: "-x").problems == [.relativeDestination])
        #expect(plan(kind: .file).problems == [.destinationFile])
        #expect(plan(kind: .nonEmptyDirectory).problems == [.destinationNonEmpty])
        #expect(plan(kind: .other).problems == [.destinationOther])
        #expect(plan(parent: false).problems == [.parentMissing])
        #expect(plan(writable: false).problems == [.parentNotWritable])
        #expect(plan(path: "/repos/main").problems == [.existingWorktree])
        #expect(plan(path: "/repos/main/child").problems == [.insideWorktree])
        #expect(plan(path: "/repos/main/.git/child").problems == [.insideWorktree, .insideGitDirectory])
        #expect(plan(path: "/repos").problems == [.containsWorktree])
        #expect(plan(path: "/repos/main-other").isReady)
        #expect(!plan(branch: nil).isReady)
        #expect(!plan(start: "HEAD", commit: nil).isReady)
        #expect(plan(commit: nil).isReady)
        #expect(plan(mode: .existingBranch, name: "existing", branch: nil, commit: nil).isReady)
    }

    @Test func `commands and suggestions`() {
        let path = "/repos/wörk tree's"
        #expect(plan(start: "HEAD", path: path).arguments == ["worktree", "add", "-b", "topic", "--", path, "HEAD"])
        #expect(plan(path: path).preview == "git worktree add -b topic -- '/repos/wörk tree'\\''s'")
        #expect(plan(mode: .existingBranch, name: "existing", path: path).arguments == ["worktree", "add", "--", path, "existing"])
        #expect(plan(mode: .detached, start: "HEAD", path: path).arguments == ["worktree", "add", "--detach", "--", path, "HEAD"])
        #expect(WorktreeAddPlan.suggestedDestination(repositoryPath: "/repos/main", branch: "feature/☕/a") == "/repos/main-feature-a")
        #expect(WorktreeAddPlan.suggestedDestination(repositoryPath: "/repos/main", branch: "...☕") == "/repos/main-worktree")
    }
}
