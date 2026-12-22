public struct PollCadence: Equatable, Sendable {
    public static let standard = PollCadence(visible: .milliseconds(200), hidden: .seconds(1))

    public let hidden: Duration
    public let visible: Duration

    public init(visible: Duration, hidden: Duration) {
        self.hidden = max(hidden, visible)
        self.visible = visible
    }

    public func interval(isVisible: Bool) -> Duration {
        isVisible ? visible : hidden
    }
}
