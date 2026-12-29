public enum DiffRequest: Equatable, Sendable {
    case git(arguments: [String], allowedStatuses: Set<Int32>)
    case conflict
    case unreadablePath
    case untrackedDirectory

    public init(row: ChangeRow) {
        guard row.gitPath.isValidUTF8, row.originalGitPath?.isValidUTF8 != false else {
            self = .unreadablePath
            return
        }

        let path = row.gitPath.display
        switch row.section {
        case .conflicts:
            self = .conflict
        case .untracked:
            if path.hasSuffix("/") {
                self = .untrackedDirectory
            } else {
                self = .git(arguments: [
                    "diff", "--no-index", "--no-color", "--no-ext-diff",
                    "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/", "--", "/dev/null", "./" + path,
                ], allowedStatuses: [0, 1])
            }
        case .staged, .unstaged:
            var arguments = [
                "-c", "core.fsmonitor=false", "--literal-pathspecs", "diff", "--no-color", "--no-ext-diff",
                "--no-textconv", "--src-prefix=a/", "--dst-prefix=b/", "--submodule=short", "-M", "--find-copies-harder",
            ]
            if row.section == .staged { arguments.append("--cached") }
            arguments.append("--")
            if let original = row.originalGitPath { arguments.append(original.display) }
            arguments.append(path)
            self = .git(arguments: arguments, allowedStatuses: [0])
        }
    }
}
