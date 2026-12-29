enum DiffPaths {
    static func pair(
        _ bytes: ArraySlice<UInt8>,
        separator: String,
        binary: Bool,
    ) -> (GitPath?, GitPath?)? {
        let delimiter = Array(separator.utf8)
        func decodePair(_ left: ArraySlice<UInt8>, _ right: ArraySlice<UInt8>) -> (GitPath?, GitPath?)? {
            guard let old = prefixed(left, prefix: "a/", allowNull: binary),
                  let new = prefixed(right, prefix: "b/", allowNull: binary) else { return nil }
            return (old, new)
        }
        if bytes.first == 34 {
            guard let (_, rest) = GitPath.readToken(bytes), rest.starts(with: delimiter) else { return nil }
            return decodePair(bytes.dropLast(rest.count), rest.dropFirst(delimiter.count))
        }
        if let quote = bytes.firstIndex(of: 34) {
            let left = bytes[..<quote]
            guard left.suffix(delimiter.count).elementsEqual(delimiter) else { return nil }
            return decodePair(left.dropLast(delimiter.count), bytes[quote...])
        }

        guard bytes.starts(with: "a/".utf8) || (binary && bytes.starts(with: "/dev/null".utf8)) else {
            return nil
        }

        // Equal paths resolve ambiguous diff headers without scanning every possible split.
        let middle = bytes.startIndex + bytes.count / 2 - delimiter.count / 2
        var equal: (GitPath?, GitPath?)?
        if middle >= bytes.startIndex, middle < bytes.endIndex,
           bytes[middle...].starts(with: delimiter),
           let pair = decodePair(bytes[..<middle], bytes[middle...].dropFirst(delimiter.count)),
           let old = pair.0, old == pair.1
        {
            if !binary { return pair }
            equal = pair
        }
        var candidate: (GitPath?, GitPath?)?
        for index in bytes.indices where bytes[index...].starts(with: delimiter) {
            let right = bytes[index...].dropFirst(delimiter.count)
            let left = bytes[..<index]
            // Cheap byte checks first so hostile repeated delimiters never trigger repeated decoding.
            guard left.starts(with: "a/".utf8) || (binary && left.elementsEqual("/dev/null".utf8)),
                  right.starts(with: "b/".utf8) || (binary && right.elementsEqual("/dev/null".utf8)),
                  let pair = decodePair(bytes[..<index], right) else { continue }
            if candidate != nil { return equal }
            candidate = pair
        }
        return candidate
    }

    /// The outer optional indicates a valid token; the inner optional represents /dev/null.
    static func prefixed(
        _ bytes: ArraySlice<UInt8>,
        prefix: String,
        allowNull: Bool = true,
    ) -> GitPath?? {
        guard let path = GitPath.decode(bytes) else { return nil }
        if allowNull, path.bytes.elementsEqual("/dev/null".utf8) { return .some(nil) }
        guard path.bytes.starts(with: prefix.utf8), path.bytes.count > prefix.utf8.count else { return nil }
        let relative = path.bytes.dropFirst(prefix.utf8.count)
        let normalized = relative.starts(with: "./".utf8) ? relative.dropFirst(2) : relative
        return .some(GitPath(bytes: Array(normalized)))
    }
}

struct FileBuilder {
    var oldPath: GitPath?
    var newPath: GitPath?
    private var oldPriority = 0
    private var newPriority = 0
    var oldMode: String?
    var newMode: String?
    var indexMode: String?
    var kind: ChangeKind = .modified
    var similarity = 0
    var hunks: [DiffHunk] = []
    var isBinary = false
    var oldSize: Int?
    var newSize: Int?

    private static let prefixes = ["--- ", "+++ ", "rename from ", "rename to ", "copy from ", "copy to ",
                                   "new file mode ", "deleted file mode ", "old mode ", "new mode ", "similarity index ", "index "]

    mutating func readHeader(_ bytes: ArraySlice<UInt8>) {
        if bytes.starts(with: "Binary files ".utf8), bytes.suffix(7).elementsEqual(" differ".utf8) {
            isBinary = true
            if let pair = DiffPaths.pair(bytes.dropFirst(13).dropLast(7), separator: " and ", binary: true) {
                if oldPriority == 0 {
                    oldPath = pair.0
                    if pair.0 == nil { kind = .added }
                }
                if newPriority == 0 {
                    newPath = pair.1
                    if pair.1 == nil { kind = .deleted }
                }
            }
            return
        }
        guard let prefix = Self.prefixes.first(where: { bytes.starts(with: $0.utf8) }) else { return }
        var raw = bytes.dropFirst(prefix.utf8.count)
        let value = String(decoding: raw, as: UTF8.self)
        switch prefix {
        case "--- ", "+++ ":
            if raw.first != 34, raw.last == 9 { raw = raw.dropLast() }
            let old = prefix == "--- "
            guard let path = DiffPaths.prefixed(raw, prefix: old ? "a/" : "b/") else { return }
            if old, oldPriority < 2 {
                oldPath = path
                oldPriority = 1
                if path == nil { kind = .added }
            } else if !old, newPriority < 2 {
                newPath = path
                newPriority = 1
                if path == nil { kind = .deleted }
            }
        case "rename from ", "rename to ", "copy from ", "copy to ":
            guard let path = GitPath.decode(raw) else { return }
            if prefix.hasSuffix("from ") {
                oldPath = path
                oldPriority = 2
            } else {
                newPath = path
                newPriority = 2
            }
            kind = prefix.hasPrefix("rename") ? .renamed(similarity: similarity) : .copied(similarity: similarity)
        case "new file mode ":
            newMode = value
            kind = .added
            oldPath = nil
            oldPriority = 1
        case "deleted file mode ":
            oldMode = value
            kind = .deleted
            newPath = nil
            newPriority = 1
        case "old mode ": oldMode = value
        case "new mode ": newMode = value
        case "index ":
            let parts = value.split(separator: " ")
            if parts.count == 2 { indexMode = String(parts[1]) }
        case "similarity index ":
            if value.hasSuffix("%"), let number = Int(value.dropLast()), (0 ... 100).contains(number) {
                similarity = number
            }
        default: break
        }
    }

    func build() -> FileDiff {
        var finalKind = kind
        switch kind {
        // Binary mode-only changes have no marker; a marker indicates content changed too.
        case .modified where !isBinary && hunks.isEmpty && oldMode != nil && newMode != nil && oldMode != newMode:
            finalKind = .modeChangeOnly
        case .renamed: finalKind = .renamed(similarity: similarity)
        case .copied: finalKind = .copied(similarity: similarity)
        default: break
        }
        let mode = newMode ?? oldMode ?? indexMode
        let fileType: FileType = mode == "120000" ? .symlink : mode == "160000" ? .submodule : .regular
        return FileDiff(
            oldGitPath: oldPath,
            newGitPath: newPath,
            kind: finalKind,
            oldMode: oldMode,
            newMode: newMode,
            hunks: isBinary ? [] : hunks,
            isBinary: isBinary,
            binarySizes: oldSize == nil && newSize == nil ? nil : BinarySizes(old: oldSize, new: newSize),
            fileType: fileType,
        )
    }
}
