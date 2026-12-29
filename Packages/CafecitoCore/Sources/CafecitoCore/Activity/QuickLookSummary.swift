import Foundation

public struct QuickLookSummary: Sendable, Equatable {
    public struct Line: Sendable, Equatable, Identifiable {
        public let id: Int
        public let title: String
        public let detail: String?
        public let timestamp: Date?
        public let isFailure: Bool
        public let accessibilityLabel: String
    }

    public static let maxLines = 8
    public static let maxTextLength = 80

    private static let editingTools: Set<String> = ["Edit", "Write", "MultiEdit", "NotebookEdit"]

    public let tabName: String
    public let folder: String?
    public let state: AgentCard.State
    public let currentAction: String?
    public let elapsed: TimeInterval?
    public let changedFileCount: Int
    public let lines: [Line]
    public let emptyMessage: String?
    public let accessibilityLabel: String

    public var elapsedText: String? {
        elapsed.map(FeedRowText.duration)
    }

    public init<Rows: RandomAccessCollection>(
        tabName: String,
        folder: String?,
        card: AgentCard,
        rows: Rows,
        now: Date,
    ) where Rows.Element == ActivityFeed.Row {
        self.tabName = Self.truncated(tabName)
        self.folder = folder
        state = card.state
        currentAction = card.latestAction.map { Self.truncated($0) }
        lines = rows.suffix(Self.maxLines).reversed().map(Self.line)
        emptyMessage = lines.isEmpty ? "No activity yet." : nil

        var paths: Set<String> = []
        var startAt: Date?
        for row in rows {
            switch row.content {
            case let .event(event):
                if event.kind == .promptSubmitted || event.kind == .sessionStarted {
                    startAt = event.timestamp
                }
            case let .toolCall(call):
                if let toolName = call.toolName, Self.editingTools.contains(toolName), call.outcome == .succeeded {
                    paths.formUnion(call.detail?.paths ?? [])
                }
            case .delegation, .quiet: break
            }
        }
        changedFileCount = paths.count

        let end = state == .working || state == .waiting ? now : card.lastEventAt
        if let start = startAt, let end {
            elapsed = max(0, end.timeIntervalSince(start))
        } else {
            elapsed = nil
        }

        var parts = [self.tabName]
        if let folder {
            parts.append(folder)
        }
        if let currentAction {
            parts.append(currentAction)
        }
        parts.append(changedFileCount == 1 ? "1 changed file" : "\(changedFileCount) changed files")
        parts.append(lines.count == 1 ? "1 line" : "\(lines.count) lines")
        accessibilityLabel = parts.joined(separator: ", ") + "."
    }

    public static func truncated(_ text: String, limit: Int = maxTextLength) -> String {
        guard limit > 0 else { return "" }
        let firstLine = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        guard firstLine.count > limit else { return firstLine }
        return String(firstLine.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    private static func line(_ row: ActivityFeed.Row) -> Line {
        let text = FeedRowText(row)
        let title = truncated(text.title)
        let detail = text.subtitle.map { truncated($0) }
        let timestamp: Date? = switch row.content {
        case let .event(event): event.timestamp
        case let .toolCall(call): call.firstSeenAt
        case let .delegation(delegation): delegation.call.firstSeenAt
        case .quiet: nil
        }
        return Line(
            id: row.id.position,
            title: title,
            detail: detail,
            timestamp: timestamp,
            isFailure: row.content.isFailedToolCall,
            accessibilityLabel: [title, detail].compactMap(\.self).joined(separator: ", "),
        )
    }
}
