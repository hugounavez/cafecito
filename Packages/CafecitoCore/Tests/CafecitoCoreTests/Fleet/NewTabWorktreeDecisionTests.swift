import CafecitoCore
import Testing

struct NewTabWorktreeDecisionTests {
    private let main = Worktree(path: "/project", head: .branch("main"))
    private let linked = Worktree(path: "/linked", head: .detached)

    @Test func `opens immediately outside a repository`() {
        #expect(NewTabWorktreeDecision.decide(.failure(.notARepository(folder: "/project"))) == .openNow)
    }

    @Test func `opens immediately with zero or one worktree`() {
        #expect(NewTabWorktreeDecision.decide(.success([])) == .openNow)
        #expect(NewTabWorktreeDecision.decide(.success([main])) == .openNow)
    }

    @Test func `asks with multiple worktrees in listing order`() {
        #expect(NewTabWorktreeDecision.decide(.success([main, linked])) == .ask([main, linked]))
    }

    @Test(arguments: [
        GitError.gitNotInstalled,
        .folderUnavailable(folder: "/project"),
        .timedOut(seconds: 10),
        .failed(status: 128, message: "fatal: broken repository"),
        .unexpectedOutput,
        .cancelled,
    ])
    func `opens with a notice for other Git errors`(error: GitError) {
        #expect(NewTabWorktreeDecision.decide(.failure(error)) == .openWithNotice("Could not list Git worktrees: \(error.message)"))
    }

    @Test func `displays branch detached and bare titles`() {
        #expect(main.displayTitle == "main")
        #expect(linked.displayTitle == "Detached HEAD")
        #expect(Worktree(path: "/bare.git", head: .bare).displayTitle == "Bare")
    }

    @Test func `disables bare worktrees and allows normal worktrees`() {
        #expect(main.unavailableReason == nil)
        #expect(linked.unavailableReason == nil)
        #expect(Worktree(path: "/bare.git", head: .bare).unavailableReason == "Bare repository, no working folder")
    }

    @Test func `disables prunable worktrees with optional reason`() {
        let missing = Worktree(path: "/missing", head: .detached, isPrunable: true)
        let explained = Worktree(path: "/missing", head: .detached, isPrunable: true, pruneReason: "gitdir missing")
        #expect(missing.unavailableReason == "Missing folder (prunable)")
        #expect(explained.unavailableReason == "Missing folder (prunable): gitdir missing")
    }

    @Test func `disables locked worktrees with optional reason`() {
        let locked = Worktree(path: "/locked", head: .detached, isLocked: true)
        let explained = Worktree(path: "/locked", head: .detached, isLocked: true, lockReason: "maintenance")
        #expect(locked.unavailableReason == "Locked")
        #expect(explained.unavailableReason == "Locked: maintenance")
    }

    @Test func `missing folder takes precedence over lock`() {
        let worktree = Worktree(path: "/missing", head: .detached, isLocked: true, isPrunable: true)
        #expect(worktree.unavailableReason == "Missing folder (prunable)")
    }
}
