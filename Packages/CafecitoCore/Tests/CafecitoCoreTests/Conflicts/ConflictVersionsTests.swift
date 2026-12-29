import CafecitoCore
import Testing

struct ConflictVersionsTests {
    @Test func `compares present modes and executable bit`() {
        let regular = ConflictVersion(mode: "100644", objectID: "a", content: .binary(size: 1))
        let executable = ConflictVersion(mode: "100755", objectID: "b", content: .binary(size: 1))
        let symlink = ConflictVersion(mode: "120000", objectID: "c", content: .symlink(target: "target"))
        #expect(executable.isExecutable)
        #expect(!regular.isExecutable)
        for (other, differs) in [(regular, false), (executable, true), (symlink, true), (.absent, false)] {
            let versions = ConflictVersions(path: GitPath("file"), kind: .bothModified, base: .absent,
                                            ours: regular, theirs: other, sides: .make(operation: .unknown, head: "main"),
                                            workingTree: .absent)
            #expect(versions.modesDiffer == differs)
        }
    }
}
