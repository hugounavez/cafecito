//
//  SessionRow.swift
//  Cafecito
//
//  Created by Hugo Reyes on 11/17/26.
//

import CafecitoData
import SwiftUI

struct SessionRow: View {
    let session: TerminalSession
    let onRename: (String) -> Void
    let onClose: () -> Void
    @State private var isEditing = false
    @State private var draft = ""
    @State private var titleWhenEditingBegan = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            StatusIcon(
                failure: session.activity.failure,
                status: session.activity.status,
                warning: session.activity.skippedLinesWarning,
            )
            VStack(alignment: .leading) {
                if isEditing {
                    TextField("Name", text: $draft)
                        .focused($focused)
                        .onSubmit { commitRename() }
                        .onChange(of: focused) { _, isFocused in
                            if !isFocused, isEditing { commitRename() }
                        }
                        .onExitCommand { isEditing = false }
                } else {
                    Text(session.title)
                        .onTapGesture(count: 2) { beginEditing() }
                }
                if let head = session.branch.head {
                    BranchLabel(head: head)
                }
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Close \(session.title)")
            .help("Close Tab")
        }
        .contextMenu {
            Button("Rename") { beginEditing() }
            Button("Close Tab", action: onClose)
        }
    }

    private func commitRename() {
        isEditing = false
        if draft.trimmingCharacters(in: .whitespacesAndNewlines) != titleWhenEditingBegan { onRename(draft) }
    }

    private func beginEditing() {
        titleWhenEditingBegan = session.title
        draft = session.title
        isEditing = true
        focused = true
    }
}
