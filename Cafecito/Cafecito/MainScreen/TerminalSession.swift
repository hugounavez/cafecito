//
//  TerminalSession.swift
//  Cafecito
//
//  Created by Hugo Reyes on 11/17/26.
//
import CafecitoData
import Darwin
import SwiftTerm
import SwiftUI

@Observable
final class TerminalSession: Identifiable {
    static let shell = "/bin/zsh"

    let activity: TabActivity
    let branch: TabBranch
    let id: UUID
    var title: String
    let view: LocalProcessTerminalView
    let isWrapped: Bool
    let launchDirectory: URL

    var isAtShellPrompt: Bool {
        guard let process = view.process, process.running else { return false }
        let pid = process.shellPid
        let fd = process.childfd
        return pid > 0 && fd >= 0 && tcgetpgrp(fd) == pid
    }

    init(
        title: String,
        fontSize: Double,
        activity: TabActivity,
        branch: TabBranch,
        directory: URL,
        shellEnvironment: [String],
    ) {
        self.activity = activity
        self.branch = branch
        id = activity.id
        self.title = title
        launchDirectory = directory
        isWrapped = !shellEnvironment.isEmpty
        view = LocalProcessTerminalView(frame: .zero)
        view.font = NSFont.monospacedSystemFont(
            ofSize: fontSize,
            weight: .regular,
        )
        view.startProcess(
            executable: Self.shell,
            args: ["-l"],
            environment: Terminal.getEnvironmentVariables(termName: "xterm-256color")
                + activity.shellEnvironment
                + shellEnvironment,
            currentDirectory: directory.path,
        )
    }

    func shutdown() {
        view.process.terminate()
        branch.stop()
        activity.stop()
    }
}
