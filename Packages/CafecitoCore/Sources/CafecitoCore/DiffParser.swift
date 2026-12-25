import Foundation

/// Parses unquoted Git diffs. Ambiguous headers such as `diff --git a/a b b/a b`
/// prefer identical paths when possible, otherwise defer to ---/+++ or rename/copy
/// from/to lines until K3 adds quoted path support.
///
/// Paths are recognised only with the default `a/` and `b/` prefixes, so callers must run
/// git with `--src-prefix=a/ --dst-prefix=b/ --no-color --no-ext-diff`.
public enum DiffParser {
    public static func parse(_ text: String) -> [FileDiff] {
        parseWithWarnings(text).files
    }

    public static func parseWithWarnings(_ text: String) -> DiffParseResult {
        var lines = text.utf8.split(separator: 10, omittingEmptySubsequences: false)
        if lines.last?.isEmpty == true { lines.removeLast() }
        var cursor = 0
        var files: [FileDiff] = []
        var warnings: [DiffWarning] = []

        while cursor < lines.count {
            let header = headerText(lines[cursor])
            cursor += 1
            guard header.hasPrefix("diff --git ") else { continue }
            var file = FileBuilder()
            let paths = String(header.dropFirst("diff --git ".count))
            // K3 extension point: decode quoted paths and binary patch headers.
            if paths.hasPrefix("\"") || paths.contains(" \"b/") {
                warnings.append(.unexpectedLine(header))
            } else {
                (file.oldPath, file.newPath) = initialPaths(paths)
            }

            while cursor < lines.count {
                let line = headerText(lines[cursor])
                if line.hasPrefix("diff --git ") { break }
                cursor += 1
                if line.hasPrefix("@@") {
                    guard let ranges = hunkRanges(line) else {
                        warnings.append(.malformedHunkHeader(line))
                        while cursor < lines.count {
                            let next = headerText(lines[cursor])
                            if next.hasPrefix("diff --git ") || next.hasPrefix("@@") { break }
                            cursor += 1
                        }
                        continue
                    }
                    let hunk = readHunk(line, ranges: ranges, lines: lines, cursor: &cursor)
                    file.hunks.append(hunk)
                    let contextCount = hunk.lines.filter { $0.kind == .context }.count
                    if contextCount + hunk.removedCount != hunk.oldCount ||
                        contextCount + hunk.addedCount != hunk.newCount {
                        warnings.append(.truncatedHunk(path: file.newPath ?? file.oldPath ?? "", header: line))
                    }
                } else if file.hunks.isEmpty {
                    file.readHeader(line, warnings: &warnings)
                } else if !line.isEmpty {
                    warnings.append(.unexpectedLine(line))
                }
            }
            files.append(file.build())
        }
        return DiffParseResult(files: files, warnings: warnings)
    }

    private static func headerText(_ bytes: String.UTF8View.SubSequence) -> String {
        String(decoding: bytes.last == 13 ? bytes.dropLast() : bytes, as: UTF8.self)
    }

    private static func initialPaths(_ paths: String) -> (String?, String?) {
        let bytes = Array(paths.utf8)
        guard bytes.starts(with: [97, 47]), bytes.count >= 7 else { return (nil, nil) }
        var split: Int?
        var ambiguous = false
        for i in 3..<(bytes.count - 3) where bytes[i] == 32 && bytes[i + 1] == 98 && bytes[i + 2] == 47 {
            if i - 2 == bytes.count - i - 3,
               bytes[2..<i].elementsEqual(bytes[(i + 3)...]) {
                return (String(decoding: bytes[2..<i], as: UTF8.self), String(decoding: bytes[(i + 3)...], as: UTF8.self))
            }
            if split != nil { ambiguous = true }
            split = i
        }
        guard let split, !ambiguous else { return (nil, nil) }
        return (String(decoding: bytes[2..<split], as: UTF8.self), String(decoding: bytes[(split + 3)...], as: UTF8.self))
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
        guard (1...2).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let start = Int(parts[0]),
              let count = parts.count == 2 ? Int(parts[1]) : 1,
              count == 0 || (start > 0 && start <= Int.max - (count - 1)) else { return nil }
        return (start, count)
    }

    private static func readHunk(
        _ header: String,
        ranges: HunkRanges,
        lines: [String.UTF8View.SubSequence],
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
            if oldConsumed == ranges.oldCount && newConsumed == ranges.newCount { break }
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
            body.append(DiffLine(kind: kind, text: String(decoding: bytes.dropFirst(), as: UTF8.self), oldLineNumber: oldNumber, newLineNumber: newNumber))
            if consumesOld { oldConsumed += 1 }
            if consumesNew { newConsumed += 1 }
            cursor += 1
        }
        return DiffHunk(header: header, oldStart: ranges.oldStart, oldCount: ranges.oldCount, newStart: ranges.newStart, newCount: ranges.newCount, sectionHeading: ranges.heading, lines: body)
    }
}

private struct FileBuilder {
    var oldPath: String?
    var newPath: String?
    var oldMode: String?
    var newMode: String?
    var kind: ChangeKind = .modified
    var similarity = 0
    var hunks: [DiffHunk] = []

    private static let prefixes = ["--- ", "+++ ", "rename from ", "rename to ", "copy from ", "copy to ",
                                   "new file mode ", "deleted file mode ", "old mode ", "new mode ", "similarity index "]

    mutating func readHeader(_ line: String, warnings: inout [DiffWarning]) {
        // K3 extension point: binary patches and quoted path decoding.
        if line.hasPrefix("Binary files ") || line == "GIT binary patch" {
            warnings.append(.unexpectedLine(line))
            return
        }
        guard let prefix = Self.prefixes.first(where: { line.hasPrefix($0) }) else { return }
        var value = String(line.dropFirst(prefix.count))
        // Git appends a tab to ---/+++ paths that contain spaces.
        if prefix == "--- " || prefix == "+++ ", value.hasSuffix("\t") { value.removeLast() }
        if value.hasPrefix("\"") {
            warnings.append(.unexpectedLine(line))
            return
        }
        switch prefix {
        case "--- ":
            if value == "/dev/null" {
                oldPath = nil
                kind = .added
            } else if value.hasPrefix("a/") {
                oldPath = String(value.dropFirst(2))
            }
        case "+++ ":
            if value == "/dev/null" {
                newPath = nil
                kind = .deleted
            } else if value.hasPrefix("b/") {
                newPath = String(value.dropFirst(2))
            }
        case "rename from ":
            oldPath = value
            kind = .renamed(similarity: similarity)
        case "rename to ":
            newPath = value
            kind = .renamed(similarity: similarity)
        case "copy from ":
            oldPath = value
            kind = .copied(similarity: similarity)
        case "copy to ":
            newPath = value
            kind = .copied(similarity: similarity)
        case "new file mode ":
            newMode = value
            kind = .added
            oldPath = nil
        case "deleted file mode ":
            oldMode = value
            kind = .deleted
            newPath = nil
        case "old mode ": oldMode = value
        case "new mode ": newMode = value
        case "similarity index ":
            if value.hasSuffix("%"), let number = Int(value.dropLast()), (0...100).contains(number) {
                similarity = number
            }
        default: break
        }
    }

    func build() -> FileDiff {
        var finalKind = kind
        switch kind {
        case .modified where hunks.isEmpty && oldMode != nil && newMode != nil && oldMode != newMode:
            finalKind = .modeChangeOnly
        case .renamed: finalKind = .renamed(similarity: similarity)
        case .copied: finalKind = .copied(similarity: similarity)
        default: break
        }
        return FileDiff(oldPath: oldPath, newPath: newPath, kind: finalKind, oldMode: oldMode, newMode: newMode, hunks: hunks)
    }
}
