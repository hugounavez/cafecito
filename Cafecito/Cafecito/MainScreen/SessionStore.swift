import CafecitoCore
import CafecitoData
import SwiftTerm
import SwiftUI

@Observable
final class SessionStore {
    private(set) var sessions: [TerminalSession] = []
    private(set) var failure: String?
    private var tabs = TabSelection<TerminalSession.ID>()
    private let activityFiles: ActivityFiles
    private let captureSettings: CaptureSettings
    private let notifier: AttentionNotifier

    init(
        captureSettings: CaptureSettings,
        notifier: AttentionNotifier,
        activityFiles: ActivityFiles = ActivityFiles(),
    ) {
        self.activityFiles = activityFiles
        self.captureSettings = captureSettings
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

    private func openSession(fontSize: Double, directory: URL) {
        let session = TerminalSession(
            title: tabs.nextTitle,
            fontSize: fontSize,
            activity: activityFiles.makeActivity(
                recorder: Bundle.main.url(forAuxiliaryExecutable: "CafecitoRecorder"),
                settings: captureSettings,
            ),
            branch: TabBranch(),
            directory: directory,
        )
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
    }

    private func syncVisibility() {
        for session in sessions {
            session.activity.setVisible(tabs.isSelected(session.id))
        }
    }
}
