import CafecitoCore
import Foundation
import Testing

struct RollbackPlanTests {
    private func inputs(
        head: RollbackHead = .branch(name: "main", commit: "aaa1111"),
        operation: String? = nil,
        status: String = "",
        warnings: Int = 0,
        checkpointCommit: String? = "bbb2222",
        ancestor: Bool = true,
        count: Int = 2,
    ) -> RollbackInputs {
        RollbackInputs(
            head: head, operation: operation,
            changes: ChangesModel(entries: StatusParser.parse(status), warningCount: warnings),
            checkpointLabel: "Before", checkpointCommit: checkpointCommit, headCommit: "aaa1111",
            isAncestorOfHead: ancestor, commitsToRemove: count, subjects: ["one", "two"], safetyTagName: "cafecito/before-rollback/x",
        )
    }

    private func refusal(_ inputs: RollbackInputs) -> RollbackRefusal? {
        if case let .failure(refusal) = RollbackPlan.decide(inputs) { refusal } else { nil }
    }

    @Test func `allows A clean rollback along the branch`() throws {
        let plan = try RollbackPlan.decide(inputs()).get()
        #expect(plan.branch == "main")
        #expect(plan.commitsToRemove == 2)
        #expect(plan.safetyTagName == "cafecito/before-rollback/x")
        #expect(plan.shortCheckpoint == "bbb2222")
        #expect(plan.subjects == ["one", "two"])
    }

    @Test func `refuses unborn and detached heads`() {
        #expect(refusal(inputs(head: .unborn)) == .unbornHead)
        #expect(refusal(inputs(head: .detached)) == .detachedHead)
        #expect(RollbackRefusal.detachedHead.message.contains("detached"))
    }

    @Test func `refuses A missing checkpoint`() {
        #expect(refusal(inputs(checkpointCommit: nil)) == .checkpointMissing)
    }

    @Test func `refuses while an operation is in progress`() {
        #expect(refusal(inputs(operation: "merge")) == .operationInProgress("merge"))
        #expect(RollbackRefusal.operationInProgress("rebase").message == "A rebase is in progress. Finish or abort it before rolling back.")
    }

    @Test func `refuses every kind of uncommitted change`() {
        for status in [" M a\0", "M  a\0", "?? a\0", "UU a\0", "A  a\0", "?? dir/\0"] {
            guard case let .uncommittedChanges(count, _, files) = refusal(inputs(status: status)) else {
                Issue.record("expected refusal for \(status)")
                continue
            }
            #expect(count == 1)
            #expect(files.count == 1)
        }
    }

    @Test func `dirty message has counts and at most three file names`() throws {
        let status = " M a\0M  b\0?? c\0?? d\0UU e\0"
        let message = try #require(refusal(inputs(status: status))).message
        #expect(message.hasPrefix("You have 5 uncommitted changes (1 conflicted, 1 staged, 1 modified, 2 untracked)."))
        #expect(message.contains("Commit, stash, or discard them first"))
        #expect(message.contains("rollback would delete them"))
        #expect(message.contains("Files: e, b, a, and 2 more."))
    }

    @Test func `singular dirty message`() throws {
        let message = try #require(refusal(inputs(status: " M a\0"))).message
        #expect(message.hasPrefix("You have 1 uncommitted change (1 modified)."))
        #expect(message.contains("discard it first"))
    }

    @Test func `a file that is staged and modified is listed once`() {
        guard case let .uncommittedChanges(count, _, files) = refusal(inputs(status: "MM a\0")) else {
            Issue.record("expected a dirty refusal")
            return
        }
        #expect(count == 2)
        #expect(files == ["a"])
    }

    @Test func `refuses when the status has unreadable entries`() {
        #expect(refusal(inputs(warnings: 2)) == .unreadableStatus(count: 2))
        #expect(RollbackRefusal.unreadableStatus(count: 1).message.contains("1 entry"))
    }

    @Test func `refuses A checkpoint outside this history`() {
        #expect(refusal(inputs(ancestor: false)) == .notAncestor)
        #expect(RollbackRefusal.notAncestor.message.contains("backwards"))
    }

    @Test func `rolling back to head is A no op`() {
        let same = RollbackInputs(
            head: .branch(name: "main", commit: "aaa1111"), changes: ChangesModel(entries: []), checkpointLabel: "x",
            checkpointCommit: "aaa1111", headCommit: "aaa1111", isAncestorOfHead: true, commitsToRemove: 0, safetyTagName: "t",
        )
        #expect(refusal(same) == .alreadyAtCheckpoint)
        #expect(RollbackRefusal.alreadyAtCheckpoint.message == "Already at this checkpoint.")
    }

    @Test func `caps the subject list`() throws {
        var many = inputs()
        many.subjects = (1 ... 30).map { "commit \($0)" }
        many.commitsToRemove = 30
        let plan = try RollbackPlan.decide(many).get()
        #expect(plan.subjects.count == RollbackPlan.subjectLimit)
        #expect(RollbackConfirmation(plan: plan).message.contains("and 10 more"))
    }

    @Test func `same plan comparison`() throws {
        let plan = try RollbackPlan.decide(inputs()).get()
        #expect(try plan.isSameOperation(as: RollbackPlan.decide(inputs()).get()))
        #expect(try !plan.isSameOperation(as: RollbackPlan.decide(inputs(count: 3)).get()))
        #expect(try !plan.isSameOperation(as: RollbackPlan.decide(inputs(head: .branch(name: "dev", commit: "aaa1111"))).get()))
    }

    @Test func `row availability follows the checkpoint and the tree`() {
        func checkpoint(ancestor: Bool, ahead: Int?) -> Checkpoint {
            Checkpoint(
                refName: "refs/tags/cafecito/checkpoint/x", label: "x", createdAt: Date(timeIntervalSince1970: 0), commit: "bbb2222",
                branch: "main", origin: .cafecito, isAncestorOfHead: ancestor, commitsAhead: ahead,
            )
        }
        #expect(RollbackPlan.availability(of: checkpoint(ancestor: true, ahead: 2), uncommittedCount: 0) == nil)
        #expect(RollbackPlan.availability(of: checkpoint(ancestor: true, ahead: nil), uncommittedCount: 0) == nil)
        #expect(RollbackPlan.availability(of: checkpoint(ancestor: true, ahead: 2), uncommittedCount: nil) == .folderBusy)
        #expect(RollbackPlan.availability(of: checkpoint(ancestor: false, ahead: nil), uncommittedCount: 0) == .notAncestor)
        #expect(RollbackPlan.availability(of: checkpoint(ancestor: true, ahead: 0), uncommittedCount: 0) == .alreadyAtCheckpoint)
        let dirty = RollbackPlan.availability(of: checkpoint(ancestor: true, ahead: 2), uncommittedCount: 3)
        #expect(dirty?.message.hasPrefix("You have 3 uncommitted changes. Commit, stash, or discard them first") == true)
    }

    @Test func `error messages say what happened`() {
        #expect(RollbackError.resetFailed(message: "boom", aftermath: .untouched, tag: "t").message
            == "Rollback failed: boom Nothing was changed (HEAD and the working tree are as they were). The safety tag t exists and can be ignored.")
        #expect(RollbackError.resetFailed(message: "boom", aftermath: .headKeptFilesChanged, tag: "t").message.contains("commits are intact"))
        #expect(RollbackError.resetFailed(message: "boom", aftermath: .unknown, tag: "t").message.contains("saved as the tag t"))
        #expect(RollbackError.safetyTagFailed(tag: "t", message: "no").message.hasSuffix("Nothing was changed."))
        #expect(RollbackError.notVerified(actual: "abc", tag: "t").message.contains("HEAD is abc"))
        #expect(RollbackError.stale.message.contains("Nothing was changed"))
    }

    @Test func `safety tag names use UTC timestamps`() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(CheckpointNaming.rollbackTagName(at: date) == "cafecito/before-rollback/20231114-221320")
        #expect(CheckpointNaming.rollbackTagName(at: date, attempt: 3) == "cafecito/before-rollback/20231114-221320-3")
        #expect(CheckpointNaming.rollbackTagMessage(label: "Before") == "Created before rolling back to Before")
    }
}
