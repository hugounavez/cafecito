import Foundation

public enum RetentionPeriod: String, CaseIterable, Sendable {
    case never
    case oneDay = "1d"
    case oneWeek = "7d"
    case thirtyDays = "30d"
}

public extension RetentionPeriod {
    var title: String {
        switch self {
        case .never: "Never"
        case .oneDay: "After 1 day"
        case .oneWeek: "After 7 days"
        case .thirtyDays: "After 30 days"
        }
    }

    var maximumAge: TimeInterval? {
        let day: TimeInterval = 24 * 60 * 60
        return switch self {
        case .never: nil
        case .oneDay: day
        case .oneWeek: 7 * day
        case .thirtyDays: 30 * day
        }
    }
}

public struct TabFile: Hashable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case events = "jsonl"
        case failure
        case legacyCapture = "capture"
        case lock
    }

    public let tab: UUID
    public let kind: Kind

    public var name: String {
        "\(tab.uuidString).\(kind.rawValue)"
    }

    public init(tab: UUID, kind: Kind) {
        self.tab = tab
        self.kind = kind
    }

    public init?(name: String) {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let tab = UUID(uuidString: String(parts[0])),
              let kind = Kind(rawValue: String(parts[1]))
        else { return nil }
        self.init(tab: tab, kind: kind)
        guard self.name.utf8.elementsEqual(name.utf8) else { return nil }
    }
}

public enum DeletionRule: Equatable, Sendable {
    case everything
    case idle(atLeast: TimeInterval)
    case closedTab
}

public extension DeletionRule {
    func kinds(
        toDeleteFrom present: Set<TabFile.Kind>,
        isLive: Bool,
        lastModified: Date,
        now: Date,
    ) -> [TabFile.Kind] {
        let selected: Set<TabFile.Kind> = switch self {
        case .everything: isLive ? present.intersection([.events, .failure]) : present
        case .closedTab: isLive ? [] : present
        case let .idle(age): !isLive && now.timeIntervalSince(lastModified) >= age ? present : []
        }
        return TabFile.Kind.allCases.filter(selected.contains)
    }
}
