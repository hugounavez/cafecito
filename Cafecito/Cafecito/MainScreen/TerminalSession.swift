//
//  TerminalSession.swift
//  Cafecito
//
//  Created by Hugo Reyes on 11/17/26.
//
import CafecitoData
import SwiftTerm
import SwiftUI

@Observable
final class TerminalSession: Identifiable {
    let activity: TabActivity
    let id: UUID
    var title: String
    let view: LocalProcessTerminalView

    init(title: String, fontSize: Double, activity: TabActivity) {
        self.activity = activity
        id = activity.id
        self.title = title
        view = LocalProcessTerminalView(frame: .zero)
        view.font = NSFont.monospacedSystemFont(
            ofSize: fontSize,
            weight: .regular,
        )
        view.startProcess(
            executable: "/bin/zsh",
            args: ["-l"],
            environment: Terminal.getEnvironmentVariables(termName: "xterm-256color")
                + ["\(ActivityFiles.environmentKey)=\(activity.eventFile.path)"],
            currentDirectory: NSHomeDirectory(),
        )
    }
}
