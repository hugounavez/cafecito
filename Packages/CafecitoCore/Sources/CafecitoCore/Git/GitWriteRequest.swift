public enum GitWriteAction: Equatable, Sendable {
    case stage, unstage
}

public struct GitWriteCommand: Equatable, Sendable {
    public let arguments: [String]
    public let paths: [GitPath]

    public init(arguments: [String], paths: [GitPath]) {
        self.arguments = arguments
        self.paths = paths
    }
}

public struct GitWritePlan: Equatable, Sendable {
    public let commands: [GitWriteCommand]
    public let unreadablePaths: [GitPath]
}

public struct GitWriteRequest: Equatable, Sendable {
    public enum Target: Equatable, Sendable {
        case rows([ChangeRow]), everything
    }

    public static let chunkSize = 200
    public let action: GitWriteAction
    public let target: Target

    public init(action: GitWriteAction, rows: [ChangeRow]) {
        self.init(action: action, target: .rows(rows))
    }

    private init(action: GitWriteAction, target: Target) {
        self.action = action
        self.target = target
    }

    public static func all(_ action: GitWriteAction) -> GitWriteRequest {
        GitWriteRequest(action: action, target: .everything)
    }

    public func plan(hasHead: Bool) -> GitWritePlan {
        switch target {
        case .everything:
            let arguments: [String] = switch action {
            case .stage: ["add", "-A"]
            case .unstage: hasHead ? ["restore", "--staged", "."] : ["reset", "-q"]
            }
            return GitWritePlan(commands: [GitWriteCommand(arguments: arguments, paths: [])], unreadablePaths: [])
        case let .rows(rows):
            let prefix: [String] = switch action {
            case .stage: ["--literal-pathspecs", "add", "--"]
            case .unstage:
                hasHead
                    ? ["--literal-pathspecs", "restore", "--staged", "--"]
                    : ["--literal-pathspecs", "rm", "--cached", "-f", "-q", "--ignore-unmatch", "--"]
            }
            var seen: Set<GitPath> = []
            var unreadable: [GitPath] = []
            var chunks: [[GitPath]] = []
            var chunk: [GitPath] = []

            for row in rows where GitWriteControls.rowAction(for: row.section) == action {
                let paths = [row.gitPath, row.kind == .renamed ? row.originalGitPath : nil].compactMap(\.self)
                var readable: [GitPath] = []
                for path in paths where seen.insert(path).inserted {
                    if path.isValidUTF8 {
                        readable.append(path)
                    } else {
                        unreadable.append(path)
                    }
                }
                if chunk.count + readable.count > Self.chunkSize {
                    chunks.append(chunk)
                    chunk = []
                }
                chunk.append(contentsOf: readable)
            }
            if !chunk.isEmpty { chunks.append(chunk) }
            let commands = chunks.map {
                GitWriteCommand(arguments: prefix + $0.map(\.display), paths: $0)
            }
            return GitWritePlan(commands: commands, unreadablePaths: unreadable)
        }
    }
}
