import Foundation

public enum CheckpointParser {
    public static let fieldSeparator: Character = "\u{1f}"
    public static let recordSeparator: Character = "\u{1e}"
    public static let format = ["%(refname)", "%(objecttype)", "%(objectname)", "%(*objecttype)", "%(*objectname)", "%(creatordate:unix)", "%(contents)"]
        .joined(separator: "%1f") + "%1e"

    public static func parse(_ output: String, limit: Int = CheckpointList.limit) -> CheckpointList {
        var checkpoints: [Checkpoint] = []
        var skipped = 0
        var seen = 0
        for record in output.split(separator: recordSeparator, omittingEmptySubsequences: true) {
            let trimmed = record.drop { $0.isNewline }
            if trimmed.allSatisfy(\.isWhitespace) { continue }
            seen += 1
            if seen > limit { break }
            if let checkpoint = parseRecord(trimmed) {
                checkpoints.append(checkpoint)
            } else {
                skipped += 1
            }
        }
        return CheckpointList(checkpoints: checkpoints, hasMore: seen > limit, skippedCount: skipped)
    }

    private static func parseRecord(_ record: Substring) -> Checkpoint? {
        let fields = record.split(separator: fieldSeparator, maxSplits: 6, omittingEmptySubsequences: false)
        guard fields.count == 7 else { return nil }
        let refName = String(fields[0])
        let objectType = fields[1]
        let objectID = String(fields[2])
        let targetType = fields[3]
        let targetID = String(fields[4])
        guard refName.hasPrefix(CheckpointNaming.refPrefix), let seconds = TimeInterval(fields[5]) else { return nil }
        let commit: String
        switch objectType {
        case "commit": commit = objectID
        case "tag" where targetType == "commit": commit = targetID
        default: return nil
        }
        guard [40, 64].contains(commit.count), commit.allSatisfy(\.isHexDigit) else { return nil }
        let date = Date(timeIntervalSince1970: seconds)
        let fallback = String(refName.dropFirst(CheckpointNaming.refPrefix.count))
        if objectType == "commit" {
            return Checkpoint(
                refName: refName, label: fallback, createdAt: date, commit: commit, branch: nil,
                origin: .foreign(note: "Lightweight tag: it has no label or branch of its own."),
            )
        }
        let message = Message(String(fields[6]))
        guard message.isCafecito else {
            return Checkpoint(
                refName: refName, label: message.label.isEmpty ? fallback : message.label, createdAt: date, commit: commit,
                branch: nil, origin: .foreign(note: "Not created by Cafecito, or its message was edited."),
            )
        }
        return Checkpoint(
            refName: refName, label: message.label.isEmpty ? fallback : message.label, createdAt: date,
            commit: commit, branch: message.branch, origin: .cafecito,
        )
    }

    struct Message {
        let label: String
        let isCafecito: Bool
        let branch: String?

        init(_ contents: String) {
            let text = contents.replacingOccurrences(of: "\r\n", with: "\n")
            let paragraphs = text.components(separatedBy: "\n\n")
            let first = paragraphs.first ?? ""
            let joined = first.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            label = joined.isEmpty ? "" : CheckpointNaming.normalizedLabel(joined)
            var version: String?
            var branch: String?
            if paragraphs.count >= 2, let last = paragraphs.last {
                for line in last.split(whereSeparator: \.isNewline) {
                    if let value = Self.value(of: CheckpointNaming.trailerKey, in: line) { version = value }
                    if let value = Self.value(of: CheckpointNaming.branchKey, in: line) { branch = value }
                }
            }
            isCafecito = version == CheckpointNaming.formatVersion
            self.branch = branch?.isEmpty == false ? branch : nil
        }

        private static func value(of key: String, in line: Substring) -> String? {
            guard line.hasPrefix(key + ":") else { return nil }
            return line.dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
        }
    }
}
