import Foundation

public enum IndexStageParser {
    public static func parse(_ data: Data) throws(GitError) -> [IndexStageEntry] {
        guard !data.isEmpty else { return [] }
        guard data.count > 1, data.last == 0 else { throw .unexpectedOutput }
        var entries: [IndexStageEntry] = []
        for record in data.dropLast().split(separator: 0, omittingEmptySubsequences: false) {
            guard let tab = record.firstIndex(of: 9), tab < record.index(before: record.endIndex) else {
                throw .unexpectedOutput
            }
            let fields = record[..<tab].split(separator: 32, omittingEmptySubsequences: false)
            guard fields.count == 3,
                  fields[0].count == 6, fields[0].allSatisfy({ (48 ... 55).contains($0) }),
                  [40, 64].contains(fields[1].count),
                  fields[1].allSatisfy({ (48 ... 57).contains($0) || (65 ... 70).contains($0) || (97 ... 102).contains($0) }),
                  fields[2].count == 1, let stage = fields[2].first, (49 ... 51).contains(stage)
            else { throw .unexpectedOutput }
            entries.append(IndexStageEntry(
                mode: String(decoding: fields[0], as: UTF8.self),
                objectID: String(decoding: fields[1], as: UTF8.self),
                stage: Int(stage - 48),
                path: GitPath(bytes: Array(record[record.index(after: tab)...])),
            ))
        }
        return entries
    }

    public static func stages(for path: GitPath, in entries: [IndexStageEntry]) -> [Int: IndexStageEntry] {
        var result: [Int: IndexStageEntry] = [:]
        for entry in entries where entry.path == path {
            result[entry.stage] = entry
        }
        return result
    }
}
