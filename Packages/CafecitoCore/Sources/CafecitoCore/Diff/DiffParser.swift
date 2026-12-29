import Foundation

/// Needs git run with `--src-prefix=a/ --dst-prefix=b/ --no-color --no-ext-diff`; other prefixes
/// give `.unresolvedPaths`. Ambiguous headers prefer equal paths, then ---/+++ and rename/copy
/// lines. Combined (`diff --cc`) diffs are skipped with a warning.
public enum DiffParser {
    public static func parse(_ text: String) -> [FileDiff] {
        parseWithWarnings(text).files
    }

    public static func parseWithWarnings(_ text: String) -> DiffParseResult {
        parseWithWarnings(Data(text.utf8))
    }

    public static func parse(_ data: Data) -> [FileDiff] {
        parseWithWarnings(data).files
    }

    public static func parseWithWarnings(_ data: Data) -> DiffParseResult {
        var lines = Array(data).split(separator: 10, omittingEmptySubsequences: false)
        if lines.last?.isEmpty == true { lines.removeLast() }
        var cursor = 0
        var files: [FileDiff] = []
        var warnings: [DiffWarning] = []

        while cursor < lines.count {
            let header = headerText(lines[cursor])
            cursor += 1
            if header.hasPrefix("diff --cc ") || header.hasPrefix("diff --combined ") {
                warnings.append(.skippedCombinedDiff(header))
                while cursor < lines.count, !headerText(lines[cursor]).hasPrefix("diff --") {
                    cursor += 1
                }
                continue
            }
            guard header.hasPrefix("diff --git ") else { continue }
            var file = FileBuilder()
            let paths = headerBytes(lines[cursor - 1]).dropFirst("diff --git ".utf8.count)
            if let pair = DiffPaths.pair(paths, separator: " ", binary: false) {
                file.oldPath = pair.0
                file.newPath = pair.1
            }

            while cursor < lines.count {
                let bytes = headerBytes(lines[cursor])
                let line = String(decoding: bytes, as: UTF8.self)
                if line.hasPrefix("diff --") { break }
                cursor += 1
                if line == "GIT binary patch" {
                    file.isBinary = true
                    file.hunks.removeAll()
                    var section = 0
                    var atStart = true
                    while cursor < lines.count {
                        let payload = headerText(lines[cursor])
                        if payload.hasPrefix("diff --git ") || payload.hasPrefix("diff --cc ") ||
                            payload.hasPrefix("diff --combined ") { break }
                        cursor += 1
                        if atStart, section < 2,
                           payload.hasPrefix("literal ") || payload.hasPrefix("delta ")
                        {
                            if payload.hasPrefix("literal "), let size = Int(payload.dropFirst(8)), size >= 0 {
                                if section == 0 { file.newSize = size } else { file.oldSize = size }
                            }
                            section += 1
                        }
                        atStart = payload.isEmpty
                    }
                    break
                }
                if file.isBinary { continue }
                if line.hasPrefix("@@") {
                    guard let ranges = hunkRanges(line) else {
                        warnings.append(.malformedHunkHeader(line))
                        while cursor < lines.count {
                            let next = headerText(lines[cursor])
                            if next.hasPrefix("diff --") || next.hasPrefix("@@") { break }
                            cursor += 1
                        }
                        continue
                    }
                    let hunk = readHunk(line, ranges: ranges, lines: lines, cursor: &cursor)
                    file.hunks.append(hunk)
                    let contextCount = hunk.lines.filter { $0.kind == .context }.count
                    if contextCount + hunk.removedCount != hunk.oldCount ||
                        contextCount + hunk.addedCount != hunk.newCount
                    {
                        warnings.append(.truncatedHunk(path: file.newPath?.display ?? file.oldPath?.display ?? "", header: line))
                    }
                } else if file.hunks.isEmpty {
                    file.readHeader(bytes)
                } else if !line.isEmpty {
                    warnings.append(.unexpectedLine(line))
                }
            }
            let built = file.build()
            if built.gitPath == nil { warnings.append(.unresolvedPaths(header: header)) }
            files.append(built)
        }
        return DiffParseResult(files: files, warnings: warnings)
    }

    private static func headerBytes(_ bytes: ArraySlice<UInt8>) -> ArraySlice<UInt8> {
        bytes.last == 13 ? bytes.dropLast() : bytes
    }

    private static func headerText(_ bytes: ArraySlice<UInt8>) -> String {
        String(decoding: headerBytes(bytes), as: UTF8.self)
    }

    private struct HunkRanges {
        let oldStart: Int
        let oldCount: Int
        let newStart: Int
        let newCount: Int
        let heading: String?
    }

    private static func hunkRanges(_ header: String) -> HunkRanges? {
        let parts = header.split(separator: " ", maxSplits: 4, omittingEmptySubsequences: false)
        guard parts.count >= 4, parts[0] == "@@", parts[3] == "@@",
              let old = parseRange(parts[1], sign: "-"),
              let new = parseRange(parts[2], sign: "+") else { return nil }
        let heading = parts.count == 5 && !parts[4].isEmpty ? String(parts[4]) : nil
        return HunkRanges(oldStart: old.0, oldCount: old.1, newStart: new.0, newCount: new.1, heading: heading)
    }

    private static func parseRange(_ text: Substring, sign: Character) -> (Int, Int)? {
        guard text.first == sign else { return nil }
        let parts = text.dropFirst().split(separator: ",", omittingEmptySubsequences: false)
        guard (1 ... 2).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48 ... 57).contains($0) } }),
              let start = Int(parts[0]),
              let count = parts.count == 2 ? Int(parts[1]) : 1,
              count == 0 || (start > 0 && start <= Int.max - (count - 1)) else { return nil }
        return (start, count)
    }

    private static func readHunk(
        _ header: String,
        ranges: HunkRanges,
        lines: [ArraySlice<UInt8>],
        cursor: inout Int,
    ) -> DiffHunk {
        var body: [DiffLine] = []
        var oldConsumed = 0
        var newConsumed = 0
        bodyLoop: while cursor < lines.count {
            let bytes = lines[cursor]
            if bytes.first == 92 {
                let text = String(decoding: bytes.dropFirst(), as: UTF8.self)
                body.append(DiffLine(kind: .noNewlineMarker, text: text.trimmingCharacters(in: .whitespacesAndNewlines), oldLineNumber: nil, newLineNumber: nil))
                cursor += 1
                continue
            }
            if oldConsumed == ranges.oldCount, newConsumed == ranges.newCount { break }
            let kind: DiffLine.Kind
            switch bytes.first {
            case 32, nil: kind = .context
            case 45: kind = .removed
            case 43: kind = .added
            default: break bodyLoop
            }
            // An invalid or excess body line ends the partial hunk.
            let consumesOld = kind != .added
            let consumesNew = kind != .removed
            guard !consumesOld || oldConsumed < ranges.oldCount,
                  !consumesNew || newConsumed < ranges.newCount else { break }
            let oldNumber = consumesOld ? ranges.oldStart + oldConsumed : nil
            let newNumber = consumesNew ? ranges.newStart + newConsumed : nil
            // Hunk text is decoded lossily for display.
            body.append(DiffLine(kind: kind, text: String(decoding: bytes.dropFirst(), as: UTF8.self), oldLineNumber: oldNumber, newLineNumber: newNumber))
            if consumesOld { oldConsumed += 1 }
            if consumesNew { newConsumed += 1 }
            cursor += 1
        }
        return DiffHunk(header: header, oldStart: ranges.oldStart, oldCount: ranges.oldCount, newStart: ranges.newStart, newCount: ranges.newCount, sectionHeading: ranges.heading, lines: body)
    }
}
