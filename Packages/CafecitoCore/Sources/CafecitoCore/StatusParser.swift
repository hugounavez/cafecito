// Git status --porcelain=v1 -z uses unquoted NUL-delimited paths.
// Rename and copy records contain the new path first, followed by the original path.
public enum StatusParser {
    public static func parse(_ text: String) -> [StatusEntry] {
        parseWithWarnings(text).entries
    }

    public static func parseWithWarnings(_ text: String) -> StatusParseResult {
        var records = text.unicodeScalars.split(separator: "\0", omittingEmptySubsequences: false)
        if records.last?.isEmpty == true { records.removeLast() }
        var iterator = records.makeIterator()
        var entries: [StatusEntry] = []
        var warnings: [StatusWarning] = []

        while let record = iterator.next() {
            let prefix = Array(record.prefix(3))
            guard prefix.count == 3, prefix[2] == " ", record.count >= 4 else {
                warnings.append(.malformedRecord(String(record)))
                continue
            }
            let index = StatusCode(rawValue: Character(prefix[0]))
            let worktree = StatusCode(rawValue: Character(prefix[1]))
            let path = String(record.dropFirst(3))
            var originalPath: String?
            if index == .renamed || index == .copied || worktree == .renamed || worktree == .copied {
                if let original = iterator.next(), !original.isEmpty {
                    originalPath = String(original)
                } else {
                    warnings.append(.missingOriginalPath(path: path))
                }
            }
            entries.append(StatusEntry(path: path, originalPath: originalPath, index: index, worktree: worktree))
        }
        return StatusParseResult(entries: entries, warnings: warnings)
    }
}
