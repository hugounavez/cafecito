import CafecitoCore
import Testing

struct RollbackConfirmationTests {
    private func plan(commitsToRemove: Int = 3) throws -> RollbackPlan {
        let inputs = RollbackInputs(
            head: .branch(name: "main", commit: "aaaaaaa1"),
            changes: ChangesModel(entries: []),
            checkpointLabel: "Before agent",
            checkpointCommit: "bbbbbbb2",
            headCommit: "aaaaaaa1",
            isAncestorOfHead: true,
            commitsToRemove: commitsToRemove,
            subjects: ["one", "two", "three"],
            safetyTagName: "cafecito/before-rollback/20240101-000000",
        )
        return try RollbackPlan.decide(inputs).get()
    }

    @Test func title() throws {
        let title = try RollbackConfirmation(plan: plan()).title
        #expect(title.contains("main"))
        #expect(title.contains("Before agent"))
        #expect(title.contains("bbbbbbb"))
    }

    @Test func message() throws {
        let message = try RollbackConfirmation(plan: plan()).message
        #expect(message.contains("3 commits will be removed from main"))
        #expect(message.contains("cafecito/before-rollback/20240101-000000"))
        #expect(message.contains("- one"))
    }

    @Test func singular() throws {
        let message = try RollbackConfirmation(plan: plan(commitsToRemove: 1)).message
        #expect(message.contains("1 commit will be removed"))
    }
}
