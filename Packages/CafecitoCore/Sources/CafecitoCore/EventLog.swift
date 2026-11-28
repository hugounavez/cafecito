public protocol EventLog: Sendable {
    func append(_ event: ActivityEvent) async throws
    func events() async throws -> [ActivityEvent]
}

public actor InMemoryEventLog: EventLog {
    private var stored: [ActivityEvent]

    public init(events: [ActivityEvent] = []) {
        stored = events
    }

    public func append(_ event: ActivityEvent) {
        stored.append(event)
    }

    public func events() -> [ActivityEvent] {
        stored
    }
}
