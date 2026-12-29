import CafecitoCore
import Foundation

public struct DiffLoader: Sendable {
    static let untrackedSizeLimit = 1_000_000
    private static let directoryMessage = "Untracked directory: Git lists it as a whole. Select a file inside it after adding it, or open the folder in Finder."
    private let git: GitService

    public init(git: GitService) {
        self.git = git
    }

    @concurrent
    public func load(row: ChangeRow, folder: URL) async -> DiffLoadState? {
        guard !Task.isCancelled else { return nil }
        switch DiffRequest(row: row) {
        case .conflict:
            return .notShown("Conflict: see conflict preview")
        case .unreadablePath:
            return .notShown("This path is not valid UTF-8, so its diff cannot be shown.")
        case .untrackedDirectory:
            return .notShown(Self.directoryMessage)
        case .git(let arguments, let allowedStatuses):
            do {
                let location = try await git.run(["rev-parse", "--show-toplevel"], in: folder)
                guard !Task.isCancelled else { return nil }
                var path = location.standardOutput
                if path.hasSuffix("\n") { path.removeLast() }
                guard path.hasPrefix("/") else { return .failed(GitError.unexpectedOutput.message) }
                let root = URL(filePath: path, directoryHint: .isDirectory)
                if row.section == .untracked {
                    if let state = inspectUntracked(root.appending(path: row.gitPath.display)) {
                        return Task.isCancelled ? nil : state
                    }
                }
                guard !Task.isCancelled else { return nil }
                let output = try await git.run(arguments, in: root, allowedStatuses: allowedStatuses)
                guard !Task.isCancelled else { return nil }
                if row.section == .untracked, output.status == 1,
                   output.standardOutput.isEmpty, !output.standardError.isEmpty {
                    return .failed(output.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                let result = DiffParser.parseWithWarnings(output.standardOutput)
                return .loaded(DiffViewModel(row: row, files: result.files, warningCount: result.warnings.count))
            } catch {
                guard !Task.isCancelled else { return nil }
                switch error {
                case .cancelled: return nil
                case .notARepository: return .failed("This folder is not inside a Git repository.")
                default: return .failed(error.message)
                }
            }
        }
    }

    private func inspectUntracked(_ url: URL) -> DiffLoadState? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            let type = attributes[.type] as? FileAttributeType
            if type == .typeDirectory { return .notShown(Self.directoryMessage) }
            if type != .typeRegular, type != .typeSymbolicLink { return .notShown("Not a regular file, not shown") }
            if type == .typeRegular,
               let size = attributes[.size] as? NSNumber,
               size.int64Value > Self.untrackedSizeLimit {
                return .notShown("Binary or large file, not shown")
            }
            return nil
        } catch let error as NSError {
            if error.domain == NSCocoaErrorDomain,
               error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError {
                return .failed("The file no longer exists.")
            }
            return .failed(error.localizedDescription)
        }
    }
}
