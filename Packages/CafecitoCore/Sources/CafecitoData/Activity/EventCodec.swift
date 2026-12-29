import CafecitoCore
import Foundation

public struct EventBatch: Sendable, Equatable {
    static let empty = EventBatch(events: [], malformedLineCount: 0)

    public let events: [ActivityEvent]
    public let malformedLineCount: Int
    public var startsOver = false
}

public struct EventCodec: Sendable {
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    public static var standard: EventCodec {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = .sortedKeys
        return EventCodec(decoder: decoder, encoder: encoder)
    }

    public init(decoder: JSONDecoder, encoder: JSONEncoder) {
        self.decoder = decoder
        self.encoder = encoder
    }

    func decode(_ lines: [Data]) -> EventBatch {
        let events = lines.compactMap { try? decoder.decode(ActivityEvent.self, from: $0) }
        return EventBatch(events: events, malformedLineCount: lines.count - events.count)
    }

    package func line(for event: ActivityEvent) throws -> Data {
        var data = try encoder.encode(event)
        data.append(0x0A)
        return data
    }
}
