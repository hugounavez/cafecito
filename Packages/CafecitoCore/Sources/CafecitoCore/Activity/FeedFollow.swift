public struct FeedFollow: Sendable, Equatable {
    public struct Position: Sendable, Equatable {
        public let offset: Double
        public let distanceToEnd: Double

        public init(offset: Double, distanceToEnd: Double) {
            self.offset = offset
            self.distanceToEnd = distanceToEnd
        }
    }

    private static let tolerance: Double = 16
    private static let jitter: Double = 0.5

    public private(set) var isFollowing = true

    public init() {}

    public mutating func moved(from old: Position, to new: Position) {
        if new.distanceToEnd <= Self.tolerance {
            isFollowing = true
        } else if old.offset - new.offset > Self.jitter, new.distanceToEnd > old.distanceToEnd {
            isFollowing = false
        }
    }

    public mutating func selected(isLatest: Bool) {
        if !isLatest {
            isFollowing = false
        }
    }

    public mutating func jumpToLatest() {
        isFollowing = true
    }

    public func needsScrollToEnd(at position: Position) -> Bool {
        isFollowing && position.distanceToEnd > Self.tolerance
    }
}
