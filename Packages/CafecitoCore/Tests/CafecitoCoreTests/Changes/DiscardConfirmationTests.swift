import CafecitoCore
import Testing

struct DiscardConfirmationTests {
    private func confirmation(_ status: String) throws -> DiscardConfirmation {
        let model = ChangesModel(entries: StatusParser.parse(status))
        let rows = model.sections.filter { DiscardConfirmation.canOfferDiscard(section: $0.section) }.flatMap(\.rows)
        return try DiscardConfirmation(plan: DiscardPlan.make(rows: rows, in: model).get())
    }

    @Test func `single row sections and labels`() throws {
        for (status, section, title) in [
            (" M Sources/Main.swift\0", ChangeSection.unstaged, "Discard changes to 1 file?"),
            ("?? Sources/new/\0", ChangeSection.untracked, "Permanently delete 1 untracked item?"),
        ] {
            let model = ChangesModel(entries: StatusParser.parse(status))
            let plan = try DiscardPlan.section(section, in: model).get()
            let copy = DiscardConfirmation(plan: plan)
            #expect(copy.title == title)
            #expect(copy.message.contains("Sources/"))
        }
        let model = ChangesModel(entries: StatusParser.parse(" M Main.swift\0 M Sources/Main.swift\0"))
        let rows = model.sections.flatMap(\.rows)
        #expect(rows.map(DiscardConfirmation.rowLabel) == ["Discard changes to Main.swift", "Discard changes to Sources/Main.swift"])
    }

    @Test func copy() throws {
        let tracked = try confirmation(" M Sources/Main.swift\0")
        #expect(tracked.title == "Discard changes to Sources/Main.swift?")
        #expect(tracked.message == "This replaces the file with the version in the index. This cannot be undone.")
        #expect(tracked.confirmTitle == "Discard Changes")
        #expect(tracked.cancelTitle == "Cancel")
        #expect(!tracked.isUntracked)
        #expect(try confirmation("MM file\0").message.contains("Your staged changes to this file are kept; only the unstaged changes are discarded."))
        let file = try confirmation("?? Sources/Main.swift\0")
        #expect(file.title == "Permanently delete Sources/Main.swift?")
        #expect(file.message == "This file is not tracked by git and cannot be recovered.")
        #expect(file.confirmTitle == "Delete File")
        #expect(file.isUntracked)
        let folder = try confirmation("?? folder/\0")
        #expect(folder.title == "Permanently delete the folder folder?")
        #expect(folder.confirmTitle == "Delete Folder")
        #expect(folder.message.contains("ignored files are left alone"))
        for (status, title, button) in [
            (" M a\0 M b\0 M c\0 M d\0", "Discard changes to 4 files?", "Discard Changes"),
            ("?? a\0?? b\0?? c\0?? d\0", "Permanently delete 4 untracked items?", "Delete Files"),
        ] {
            let copy = try confirmation(status)
            #expect(copy.title == title)
            #expect(copy.confirmTitle == button)
            #expect(copy.message.contains("a, b, c and 1 more"))
            #expect(!copy.message.lowercased().contains("undo "))
        }
        #expect(DiscardConfirmation.headerLabel(.unstaged) == "Discard All Changes…")
        #expect(DiscardConfirmation.headerLabel(.untracked) == "Delete All Untracked…")
        #expect(!DiscardConfirmation.canOfferDiscard(section: .staged))
        #expect(!DiscardConfirmation.canOfferDiscard(section: .conflicts))
    }
}
