import Foundation

public struct ChangesSelectionRequest: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        case select(ChangeRowID)
        case noChange(path: String, mayBeHidden: Bool)

        public var message: String? {
            guard case let .noChange(path, mayBeHidden) = self else { return nil }
            let name = path.split(separator: "/").last.map(String.init) ?? path
            if mayBeHidden { return "\(name) was not found in the changes shown (the list is cut off)" }
            return "\(name) has no uncommitted changes (it may be committed or reverted)"
        }

        public var detail: String? {
            guard case let .noChange(path, mayBeHidden) = self else { return nil }
            return mayBeHidden ? path + "\nThis file may be among the changes not shown." : path
        }
    }

    private static let fallbackOrder: [ChangeSection] = [.unstaged, .staged, .untracked, .conflicts]

    public let path: GitPath
    public let preferredSection: ChangeSection

    public init(path: GitPath, preferredSection: ChangeSection = .unstaged) {
        self.path = path
        self.preferredSection = preferredSection
    }

    public func outcome(in model: ChangesModel) -> Outcome {
        let order = [preferredSection] + Self.fallbackOrder.filter { $0 != preferredSection }
        let rows = model.sections.flatMap(\.rows)
        let direct = rows.filter { $0.gitPath == path }
        let renamedFrom = rows.filter { $0.originalGitPath == path }
        let exact = direct.isEmpty ? renamedFrom : direct
        let inUntrackedFolder = rows.filter { $0.section == .untracked && $0.gitPath.bytes.last == 47 && path.bytes.starts(with: $0.gitPath.bytes) }
        // A cut-off list may hide the exact or the other case variant, so the fallback is not safe then.
        let fallback = model.hiddenCount == 0 ? foldedMatches(in: rows) : []
        let found = !exact.isEmpty ? exact : !inUntrackedFolder.isEmpty ? inUntrackedFolder : fallback
        if let row = order.lazy.compactMap({ section in found.first { $0.section == section } }).first {
            return .select(row.id)
        }
        return .noChange(path: path.display, mayBeHidden: model.hiddenCount > 0)
    }

    // Only when exactly one file matches: two files differing only by case must never be mixed up.
    private func foldedMatches(in rows: [ChangeRow]) -> [ChangeRow] {
        let target = Self.folded(path)
        guard path.isValidUTF8 else { return [] }
        let matches = rows.filter {
            ($0.gitPath.isValidUTF8 && Self.folded($0.gitPath) == target)
                || ($0.originalGitPath.map { $0.isValidUTF8 && Self.folded($0) == target } ?? false)
        }
        let files = Set(matches.map { $0.gitPath.bytes })
        return files.count == 1 ? matches : []
    }

    private static func folded(_ path: GitPath) -> String {
        path.display.precomposedStringWithCanonicalMapping.lowercased()
    }
}

public struct PendingChangesRequest: Equatable, Sendable {
    private var request: ChangesSelectionRequest?
    private var folder: URL?

    public init() {}

    public var isPending: Bool { request != nil }

    public mutating func submit(_ request: ChangesSelectionRequest, folder: URL) {
        self.request = request
        self.folder = folder
    }

    public mutating func cancel() {
        request = nil
        folder = nil
    }

    public mutating func folderChanged(to newFolder: URL?) {
        if newFolder != folder { cancel() }
    }

    public mutating func consume(for loadedFolder: URL, model: ChangesModel) -> ChangesSelectionRequest.Outcome? {
        guard let request, folder == loadedFolder else { return nil }
        cancel()
        return request.outcome(in: model)
    }
}
