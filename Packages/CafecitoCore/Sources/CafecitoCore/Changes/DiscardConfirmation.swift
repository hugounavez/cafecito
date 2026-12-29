public struct DiscardConfirmation: Equatable, Sendable {
    public let title: String
    public let message: String
    public let confirmTitle: String
    public let cancelTitle = "Cancel"
    public let isUntracked: Bool

    public init(plan: DiscardPlan) {
        isUntracked = plan.kind == .untracked
        let names = plan.rows.map(Self.name)
        let name = names.first ?? ""
        let count = names.count
        let list = names.prefix(3).joined(separator: ", ") + (count > 3 ? " and \(count - 3) more" : "")
        if plan.kind == .tracked {
            confirmTitle = "Discard Changes"
            if count == 1, plan.coversSection == nil {
                title = "Discard changes to \(name)?"
                let staged = plan.alsoStaged.isEmpty ? "" : " Your staged changes to this file are kept; only the unstaged changes are discarded."
                message = "This replaces the file with the version in the index. This cannot be undone." + staged
            } else {
                title = "Discard changes to \(count) \(count == 1 ? "file" : "files")?"
                message = "\(list) will be replaced with \(count == 1 ? "the version" : "the versions") in the index. This cannot be undone."
            }
        } else if count == 1, plan.coversSection == nil {
            if plan.rows.first?.gitPath.bytes.last == 47 {
                title = "Permanently delete the folder \(name)?"
                message = "Everything inside it that is not tracked by git will be deleted and cannot be recovered; ignored files are left alone."
                confirmTitle = "Delete Folder"
            } else {
                title = "Permanently delete \(name)?"
                message = "This file is not tracked by git and cannot be recovered."
                confirmTitle = "Delete File"
            }
        } else {
            title = "Permanently delete \(count) untracked \(count == 1 ? "item" : "items")?"
            message = "\(list). \(count == 1 ? "This item is" : "These items are") not tracked by git and cannot be recovered. Ignored files are left alone."
            if count == 1 {
                confirmTitle = plan.rows.first?.gitPath.bytes.last == 47 ? "Delete Folder" : "Delete File"
            } else {
                confirmTitle = "Delete Files"
            }
        }
    }

    private static func name(_ row: ChangeRow) -> String {
        String(decoding: row.gitPath.bytes.last == 47 ? row.gitPath.bytes.dropLast() : row.gitPath.bytes[...], as: UTF8.self)
    }

    public static func rowLabel(_ row: ChangeRow) -> String {
        (row.section == .untracked ? "Delete " : "Discard changes to ") + name(row)
    }

    public static func rowHelp(_ row: ChangeRow) -> String {
        if row.section == .untracked, row.gitPath.bytes.last == 47 {
            return "Delete \(name(row)) and its untracked contents"
        }
        return rowLabel(row)
    }

    public static func headerLabel(_ section: ChangeSection) -> String {
        section == .untracked ? "Delete All Untracked…" : "Discard All Changes…"
    }

    public static func canOfferDiscard(section: ChangeSection) -> Bool {
        section == .unstaged || section == .untracked
    }
}
