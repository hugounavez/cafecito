public struct IndexStageEntry: Equatable, Sendable {
    public let mode: String
    public let objectID: String
    public let stage: Int
    public let path: GitPath

    public init(mode: String, objectID: String, stage: Int, path: GitPath) {
        self.mode = mode
        self.objectID = objectID
        self.stage = stage
        self.path = path
    }
}
