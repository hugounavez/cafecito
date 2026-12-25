import CafecitoCore
import Testing

struct WorktreeTests {
    @Test func `parses git porcelain records in order`() {
        let output = """
        worktree /Users/dev/project
        HEAD 1234567890abcdef1234567890abcdef12345678
        branch refs/heads/main

        worktree /Users/dev/linked project
        HEAD 1234567890abcdef1234567890abcdef12345678
        branch refs/heads/feature/topic
        locked maintenance in progress

        worktree /Users/dev/detached
        HEAD 1234567890abcdef1234567890abcdef12345678
        detached
        locked

        worktree /Users/dev/repository.git
        bare

        worktree /Users/dev/missing
        HEAD 1234567890abcdef1234567890abcdef12345678
        branch refs/custom/topic
        prunable gitdir file points to non-existent location
        future-field ignored
        """
        let sha = "1234567890abcdef1234567890abcdef12345678"
        #expect(Worktree.parse(porcelain: output) == [
            Worktree(path: "/Users/dev/project", head: .branch("main"), commit: sha),
            Worktree(path: "/Users/dev/linked project", head: .branch("feature/topic"), commit: sha, isLocked: true, lockReason: "maintenance in progress"),
            Worktree(path: "/Users/dev/detached", head: .detached, commit: sha, isLocked: true),
            Worktree(path: "/Users/dev/repository.git", head: .bare),
            Worktree(path: "/Users/dev/missing", head: .branch("refs/custom/topic"), commit: sha, isPrunable: true, pruneReason: "gitdir file points to non-existent location"),
        ])
        let linked = Worktree.parse(porcelain: output).dropFirst().first
        #expect(linked?.folderName == "linked project")
        #expect(linked?.id == "/Users/dev/linked project")
    }

    @Test(arguments: ["", "  \n\n\t", "HEAD abc\nbranch refs/heads/main"])
    func `ignores empty or pathless records`(output: String) {
        #expect(Worktree.parse(porcelain: output).isEmpty)
    }

    @Test func `accepts extra blank lines and unborn HEAD`() {
        let output = "\n\nHEAD abc\n\n\nworktree /fresh\nHEAD 0000000000000000000000000000000000000000\nbranch refs/heads/main\nprunable\n\n\n"
        #expect(Worktree.parse(porcelain: output) == [
            Worktree(path: "/fresh", head: .branch("main"), commit: "0000000000000000000000000000000000000000", isPrunable: true),
        ])
    }
}
