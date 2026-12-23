//
//  TerminalSession.swift
//  Cafecito
//
//  Created by Hugo Reyes on 11/17/26.
//
import CafecitoCore
import CafecitoData
import Darwin
import SwiftTerm
import SwiftUI

@Observable
final class TerminalSession: Identifiable {
    let activity: TabActivity
    let branch: TabBranch
    let id: UUID
    var customName: String?
    var currentDirectory: URL?

    var title: String {
        TabTitle.display(
            customName: customName,
            automatic: TabTitle.automatic(directory: currentDirectory?.path, home: NSHomeDirectory()),
        )
    }
    let view: LocalProcessTerminalView
    let find: TerminalFind
    let isWrapped: Bool

    var isAtShellPrompt: Bool {
        guard let process = view.process, process.running else { return false }
        let pid = process.shellPid
        let fd = process.childfd
        return pid > 0 && fd >= 0 && tcgetpgrp(fd) == pid
    }

    init(
        customName: String?,
        fontSize: Double,
        activity: TabActivity,
        branch: TabBranch,
        directory: URL,
        shell: String,
        shellEnvironment: [String],
        userEnvironment: [String],
    ) {
        self.activity = activity
        self.branch = branch
        id = activity.id
        self.customName = customName
        currentDirectory = directory
        isWrapped = !shellEnvironment.isEmpty
        view = LocalProcessTerminalView(frame: .zero)
        find = TerminalFind(view: view)
        view.font = NSFont.monospacedSystemFont(
            ofSize: fontSize,
            weight: .regular,
        )
        view.startProcess(
            executable: shell,
            args: ["-l"],
            environment: UserEnvironment.merge(userEnvironment, into: Terminal.getEnvironmentVariables(termName: "xterm-256color"))
                + activity.shellEnvironment
                + shellEnvironment
                + ["SHELL=\(shell)"],
            currentDirectory: directory.path,
        )
    }

    func shutdown() {
        view.process.terminate()
        branch.stop()
        activity.stop()
    }
}
