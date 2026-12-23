//
//  SessionRow.swift
//  Cafecito
//
//  Created by Hugo Reyes on 11/17/26.
//

import CafecitoData
import SwiftUI

struct SessionRow: View {
    @Bindable var session: TerminalSession
    @State private var isEditing = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack {
            StatusIcon(
                capture: session.activity.captureState,
                failure: session.activity.failure,
                status: session.activity.status,
                warning: session.activity.skippedLinesWarning,
            )
            VStack(alignment: .leading) {
                if isEditing {
                    TextField("Name", text: $session.title)
                        .focused($focused)
                        .onSubmit { isEditing = false }
                        .onExitCommand { isEditing = false }
                } else {
                    Text(session.title)
                        .onTapGesture(count: 2) { beginEditing() }
                }
                if let head = session.branch.head {
                    BranchLabel(head: head)
                }
            }
        }
        .contextMenu {
            Button("Rename") { beginEditing() }
            CapturePicker(activity: session.activity)
        }
    }

    private func beginEditing() {
        isEditing = true
        focused = true
    }
}
