public struct ConflictVersions: Equatable, Sendable {
    public let path: GitPath
    public let kind: ConflictKind
    public let base: ConflictVersion
    public let ours: ConflictVersion
    public let theirs: ConflictVersion
    public let sides: ConflictSides
    public let workingTree: ConflictContent

    public init(path: GitPath, kind: ConflictKind, base: ConflictVersion, ours: ConflictVersion,
                theirs: ConflictVersion, sides: ConflictSides, workingTree: ConflictContent)
    {
        self.path = path
        self.kind = kind
        self.base = base
        self.ours = ours
        self.theirs = theirs
        self.sides = sides
        self.workingTree = workingTree
    }

    public var modesDiffer: Bool {
        Set([base, ours, theirs].compactMap(\.mode)).count > 1
    }
}
