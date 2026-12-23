import CafecitoCore
import CafecitoData
import SwiftTerm
import SwiftUI

@Observable
final class SessionStore {
    private(set) var sessions: [TerminalSession] = []
    private(set) var failure: String?
    private(set) var shellNotice: String?
    private var dismissedShellNotice: String?
    private(set) var pendingClose: TerminalSession?
    private var tabs = TabSelection<TerminalSession.ID>()
    private let activityFiles: ActivityFiles
    private let captureSettings: CaptureSettings
    private let dataRetention: DataRetention
    private let notifier: AttentionNotifier
    private let defaults: UserDefaults
    private let shellLauncher: ShellLauncher
    private let hasRunningChild: (TerminalSession) -> Bool

    init(
        captureSettings: CaptureSettings,
        dataRetention: DataRetention,
        notifier: AttentionNotifier,
        activityFiles: ActivityFiles = ActivityFiles(),
        defaults: UserDefaults = .standard,
        shellLauncher: ShellLauncher = ShellLauncher(shell: TerminalSession.shell, plugin: Bundle.main.resourceURL?.appending(path: "claude-code", directoryHint: .isDirectory)),
        hasRunningChild: @escaping (TerminalSession) -> Bool = { ProcessTree.hasChild(below: $0.view.process.shellPid) },
    ) {
        self.defaults = defaults
        self.shellLauncher = shellLauncher
        self.hasRunningChild = hasRunningChild
        self.activityFiles = activityFiles
        self.captureSettings = captureSettings
        self.dataRetention = dataRetention
        self.notifier = notifier
    }

    var selection: TerminalSession.ID? {
        get { tabs.selected }
        set {
            tabs.selected = newValue
            failure = nil
            syncVisibility()
        }
    }

    var selectedSession: TerminalSession? {
        sessions.first { tabs.isSelected($0.id) }
    }

    func requestClose(_ session: TerminalSession) {
        guard pendingClose == nil, sessions.contains(where: { $0.id == session.id }) else { return }
        if hasRunningChild(session) {
            pendingClose = session
        } else {
            close(session)
        }
    }

    func confirmClose() {
        guard let session = pendingClose else { return }
        pendingClose = nil
        close(session)
    }

    func cancelClose() {
        pendingClose = nil
    }

    private func close(_ session: TerminalSession) {
        session.shutdown()
        notifier.stopObserving(session.activity)
        sessions.removeAll { $0.id == session.id }
        tabs.remove(session.id)
        syncVisibility()
        dataRetention.deleteClosedTab(session.id)
    }

    func addSessionInCurrentFolder(fontSize: Double) {
        guard let selected = selectedSession else {
            addSession(fontSize: fontSize)
            return
        }
        let current = ProcessDirectory.current(ofProcess: selected.view.process.shellPid)
        let resolved = NewTabDirectory.inCurrentFolder(of: current)
        openSession(fontSize: fontSize, directory: resolved.directory)
        failure = resolved.failure?.errorDescription
    }

    func dismissFailure() {
        failure = nil
    }

    func addSession(fontSize: Double) {
        failure = nil
        openSession(fontSize: fontSize, directory: NewTabDirectory.home)
    }

    func runClaude(fontSize: Double) {
        failure = nil
        guard shellLauncher.pluginDirectory != nil else {
            failure = "The Cafecito plugin is missing from the app, so Claude cannot be run with activity capture."
            return
        }
        let session: TerminalSession
        if let selected = selectedSession, selected.isAtShellPrompt {
            session = selected
        } else {
            session = openSession(fontSize: fontSize, directory: NewTabDirectory.home)
        }
        guard let input = ClaudeCommand.terminalInput(
            isWrapped: session.isWrapped,
            pluginDirectory: shellLauncher.pluginDirectory,
        ) else {
            failure = "Could not build the Claude command."
            return
        }
        guard let process = session.view.process else {
            failure = "Could not send the Claude command to the terminal."
            return
        }
        process.send(data: Array(input.utf8)[...]) { [weak self] result in
            if case .failure = result {
                Task { @MainActor in
                    self?.failure = "Could not send the Claude command to the terminal."
                }
            }
        }
    }

    @discardableResult
    private func openSession(fontSize: Double, directory: URL) -> TerminalSession {
        let launch = shellLauncher.launch(wrapsClaude: ClaudeWrapperSetting.isEnabled(in: defaults))
        showShellNotice(launch.notice)
        let session = TerminalSession(
            title: tabs.nextTitle,
            fontSize: fontSize,
            activity: activityFiles.makeActivity(
                recorder: Bundle.main.url(forAuxiliaryExecutable: "CafecitoRecorder"),
                settings: captureSettings,
            ),
            branch: TabBranch(),
            directory: directory,
            shellEnvironment: launch.environment,
        )
        if session.isWrapped {
            Task { [weak activity = session.activity] in
                let environmentPath = ProcessInfo.processInfo.environment["PATH"] ?? ""
                let path = await LoginShellPath().path(
                    shell: TerminalSession.shell,
                    fallback: environmentPath.isEmpty ? "/usr/bin:/bin:/usr/local/bin:/opt/homebrew/bin" : environmentPath,
                )
                activity?.notePython(available: PythonLocator().isAvailable(path: path))
            }
        }
        session.branch.start { [weak view = session.view] in view?.process.shellPid ?? 0 }
        session.activity.watchClaude { [weak view = session.view] in view?.process.shellPid ?? 0 }
        let tab = session.id
        notifier.observe(
            session.activity,
            isInForeground: { [weak self, weak view = session.view] in
                NSApp.isActive && view?.window?.occlusionState.contains(.visible) == true && self?.tabs.isSelected(tab) == true
            },
            select: { [weak self] in self?.selection = tab },
        )
        sessions.append(session)
        tabs.add(session.id)
        syncVisibility()
        return session
    }

    func dismissShellNotice() {
        dismissedShellNotice = shellNotice
        shellNotice = nil
    }

    // A dismissed message stays hidden until the problem changes, so a permanent one does not nag on every tab.
    private func showShellNotice(_ notice: String?) {
        guard let notice else {
            shellNotice = nil
            dismissedShellNotice = nil
            return
        }
        if notice != dismissedShellNotice { shellNotice = notice }
    }

    private func syncVisibility() {
        for session in sessions {
            session.activity.setVisible(tabs.isSelected(session.id))
        }
    }
}
