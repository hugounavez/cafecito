//
//  TerminalPane.swift
//  Cafecito
//
//  Created by Hugo Reyes on 11/17/26.
//

import SwiftTerm
import SwiftUI

struct TerminalPane: NSViewRepresentable {
    let session: TerminalSession
    @AppStorage("fontSize") private var fontSize = 13.0

    func makeNSView(context _: Context) -> DroppableTerminalView {
        session.view
    }

    func updateNSView(
        _ nsView: DroppableTerminalView,
        context _: Context,
    ) {
        nsView.font = NSFont.monospacedSystemFont(
            ofSize: fontSize,
            weight: .regular,
        )
    }
}
