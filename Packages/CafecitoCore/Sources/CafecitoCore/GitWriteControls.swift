public enum GitWriteControls {
    public static func rowAction(for section: ChangeSection) -> GitWriteAction? {
        switch section {
        case .unstaged, .untracked: .stage
        case .staged: .unstage
        case .conflicts: nil
        }
    }

    public static func headerAction(for section: ChangeSection, in model: ChangesModel) -> GitWriteAction? {
        switch section {
        case .staged: return .unstage
        case .conflicts: return nil
        case .unstaged, .untracked:
            let first = [ChangeSection.unstaged, .untracked].first { candidate in
                model.sections.contains { $0.section == candidate }
            }
            return section == first ? .stage : nil
        }
    }

    public static func isEnabled(rowCount: Int, isBusy: Bool, hasConflicts: Bool) -> Bool {
        rowCount > 0 && !isBusy && !hasConflicts
    }

    public static func rowLabel(_ action: GitWriteAction, row: ChangeRow) -> String {
        let path = row.gitPath.display
        let name = path.split(separator: "/").last.map(String.init) ?? path
        return "\(action == .stage ? "Stage" : "Unstage") \(name)"
    }

    public static func rowHelp(_ action: GitWriteAction, row: ChangeRow) -> String {
        if action == .stage, row.section == .untracked, row.gitPath.display.hasSuffix("/") {
            return "Stage \(row.gitPath.display) and everything inside it"
        }
        return rowLabel(action, row: row)
    }

    public static func headerLabel(_ action: GitWriteAction) -> String {
        action == .stage ? "Stage All" : "Unstage All"
    }

    public static func headerHelp(_ action: GitWriteAction, hasConflicts: Bool) -> String {
        if hasConflicts {
            return "Unavailable while there are conflicts: resolve them first"
        }
        return switch action {
        case .stage: "Stage every change in the repository, including untracked files"
        case .unstage: "Unstage every staged change in the repository"
        }
    }

    public static func selection(
        after request: GitWriteRequest,
        previous: ChangeRowID?,
        in model: ChangesModel,
    ) -> ChangeRowID? {
        guard let previous else { return nil }
        let includesPrevious = switch request.target {
        case .everything: true
        case .rows(let rows): rows.contains { $0.id == previous }
        }
        if rowAction(for: previous.section) == request.action, includesPrevious {
            let sections: [ChangeSection] = request.action == .stage ? [.staged] : [.unstaged, .untracked]
            for section in sections {
                let id = ChangeRowID(section: section, gitPath: previous.gitPath)
                if model.row(for: id) != nil { return id }
            }
        }
        return model.row(for: previous) != nil ? previous : nil
    }
}
