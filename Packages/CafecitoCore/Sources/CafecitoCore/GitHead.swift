import Foundation

public enum GitHead: Equatable, Sendable {
    case branch(String)
    case detached(commit: String)
    case unreadable(reason: String)

    public init(headFile contents: String) {
        let line = contents.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.hasPrefix("ref:") {
            self.init(reference: line.dropFirst("ref:".count).trimmingCharacters(in: .whitespaces))
        } else if [40, 64].contains(line.count), line.allSatisfy(\.isHexDigit) {
            self = .detached(commit: String(line.prefix(7)))
        } else {
            self = .unreadable(reason: "HEAD is not in a known format")
        }
    }

    private init(reference: String) {
        let prefix = "refs/heads/"
        let name = String(reference.dropFirst(prefix.count))
        let hidden: [Unicode.GeneralCategory] = [.control, .format, .lineSeparator, .paragraphSeparator]
        if reference == "refs/heads/.invalid" {
            self = .unreadable(reason: "Repositories that use reftable are not supported")
        } else if reference.hasPrefix(prefix), !name.isEmpty, name.count <= 255,
                  !name.unicodeScalars.contains(where: { hidden.contains($0.properties.generalCategory) })
        {
            self = .branch(name)
        } else {
            self = .unreadable(reason: "HEAD does not name a local branch")
        }
    }

    public var label: String {
        switch self {
        case let .branch(name): name
        case let .detached(commit): commit
        case .unreadable: "Branch unreadable"
        }
    }

    public var summary: String {
        switch self {
        case let .branch(name): "Git branch \(name)"
        case let .detached(commit): "Detached HEAD at \(commit)"
        case let .unreadable(reason): "Branch unreadable. \(reason)"
        }
    }
}
