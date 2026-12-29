import Foundation

public enum StatusFormat: Sendable {
    case nulSeparated, lines
}

public enum StatusParser {
    public static func parse(_ text: String, format: StatusFormat = .nulSeparated) -> [StatusEntry] {
        parseWithWarnings(text, format: format).entries
    }

    public static func parse(_ data: Data, format: StatusFormat = .nulSeparated) -> [StatusEntry] {
        parseWithWarnings(data, format: format).entries
    }

    public static func parseWithWarnings(_ text: String, format: StatusFormat = .nulSeparated) -> StatusParseResult {
        parseWithWarnings(Data(text.utf8), format: format)
    }

    public static func parseWithWarnings(_ data: Data, format: StatusFormat = .nulSeparated) -> StatusParseResult {
        var records = Array(data).split(separator: format == .nulSeparated ? 0 : 10, omittingEmptySubsequences: false)
        if records.last?.isEmpty == true { records.removeLast() }
        var iterator = records.makeIterator()
        var entries: [StatusEntry] = []
        var warnings: [StatusWarning] = []

        while let record = iterator.next() {
            let prefix = Array(record.prefix(3))
            let display = String(decoding: record, as: UTF8.self)
            guard prefix.count == 3, prefix[2] == 32, record.count >= 4 else {
                warnings.append(.malformedRecord(display))
                continue
            }
            let index = StatusCode(rawValue: Character(UnicodeScalar(prefix[0])))
            let worktree = StatusCode(rawValue: Character(UnicodeScalar(prefix[1])))
            let renamed = [index, worktree].contains { $0 == .renamed || $0 == .copied }
            let value = record.dropFirst(3)
            var path = GitPath(bytes: Array(value))
            var original: GitPath?
            if format == .nulSeparated {
                if renamed, let next = iterator.next(), !next.isEmpty {
                    original = GitPath(bytes: Array(next))
                }
            } else {
                let arrow = Array(" -> ".utf8)
                let first: GitPath?
                let rest: ArraySlice<UInt8>
                if renamed, value.first != 34,
                   let split = value.indices.first(where: { value[$0...].starts(with: arrow) })
                {
                    first = GitPath.decode(value[..<split])
                    rest = value[split...]
                } else if let token = GitPath.readToken(value) {
                    (first, rest) = token
                } else {
                    first = nil
                    rest = value.suffix(0)
                }
                guard let first, !first.bytes.isEmpty else {
                    warnings.append(.malformedRecord(display))
                    continue
                }
                path = first
                if renamed, rest.starts(with: arrow) {
                    guard let new = GitPath.decode(rest.dropFirst(arrow.count)), !new.bytes.isEmpty else {
                        warnings.append(.malformedRecord(display))
                        continue
                    }
                    original = first
                    path = new
                } else if !rest.isEmpty {
                    warnings.append(.malformedRecord(display))
                    continue
                }
            }
            if renamed, original == nil {
                warnings.append(.missingOriginalPath(path: path.display))
            }
            entries.append(StatusEntry(gitPath: path, originalGitPath: original, index: index, worktree: worktree))
        }
        return StatusParseResult(entries: entries, warnings: warnings)
    }
}
