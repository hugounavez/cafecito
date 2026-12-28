public struct ConflictVersion: Equatable, Sendable {
    public let mode: String?
    public let objectID: String?
    public let content: ConflictContent

    public init(mode: String?, objectID: String?, content: ConflictContent) {
        self.mode = mode
        self.objectID = objectID
        self.content = content
    }

    public static let absent = Self(mode: nil, objectID: nil, content: .absent)
    public var isExecutable: Bool { mode == "100755" }
}
