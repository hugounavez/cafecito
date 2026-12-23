import CafecitoCore
import CafecitoData
import SwiftTerm
import SwiftUI

struct ContentView: View {
    private let activityFiles: ActivityFiles
    private let captureSettings: CaptureSettings
    private let dataRetention: DataRetention
    private let notifier: AttentionNotifier
    @AppStorage("fontSize") private var fontSize = 13.0
    @State private var selection: TerminalSession.ID?
    @State private var sessions: [TerminalSession] = []
    @SceneStorage("showsActivityFeed") private var showsActivityFeed = true
    @State private var paneSwitchRequests = 0
    @FocusState private var isFeedFocused: Bool

    init(
        captureSettings: CaptureSettings,
        dataRetention: DataRetention,
        notifier: AttentionNotifier,
        activityFiles: ActivityFiles = ActivityFiles(),
    ) {
        self.activityFiles = activityFiles
        self.captureSettings = captureSettings
        self.dataRetention = dataRetention
        self.notifier = notifier
    }

    var body: some View {
        NavigationSplitView {
            List(
                sessions,
                selection: $selection,
            ) { session in
                SessionRow(session: session)
            }
            .toolbar {
                Button(
                    "New Tab",
                    systemImage: "plus",
                    action: addSession,
                )
            }
        } detail: {
            if let session = sessions.first(where: { $0.id == selection }) {
                VStack(spacing: 0) {
                    if let message = session.activity.captureState.failureMessage {
                        CaptureFailureBanner(message: message, retry: session.activity.retryCaptureMode)
                    }
                    HSplitView {
                        TerminalPane(session: session)
                            .id(session.id)
                            .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                            .layoutPriority(1)
                        if showsActivityFeed {
                            ActivityFeedView(activity: session.activity, isFocused: $isFeedFocused) {
                                focusTerminal(session.view)
                            }
                                .id(session.id)
                                .frame(minWidth: 240, idealWidth: 300, maxWidth: 480, maxHeight: .infinity)
                        }
                    }
                }
                .toolbar {
                    CaptureMenu(activity: session.activity)
                    Toggle("Activity", systemImage: "sidebar.trailing", isOn: $showsActivityFeed)
                        .help("Show or hide the activity pane")
                }
                .focusedSceneValue(\.paneSwitchRequests, $paneSwitchRequests)
                .onChange(of: paneSwitchRequests) {
                    switchPaneFocus(terminal: session.view)
                }
            } else {
                Text("Select a tab")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let message = dataRetention.failure {
                    CaptureFailureBanner(message: message, actionTitle: "Dismiss", retry: dataRetention.dismissFailure)
                }
                if let message = notifier.failure {
                    CaptureFailureBanner(message: message, actionTitle: "Dismiss", retry: notifier.dismissFailure)
                }
            }
        }
        .onChange(of: selection, syncVisibility)
        .task { await notifier.refreshAuthorization() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await notifier.refreshAuthorization() }
        }
        .onAppear {
            dataRetention.startSchedule()
            if sessions.isEmpty {
                addSession()
            }
        }
    }

    private func switchPaneFocus(terminal: NSView) {
        if terminal.window?.firstResponder === terminal {
            showsActivityFeed = true
            Task { isFeedFocused = true }
        } else {
            focusTerminal(terminal)
        }
    }

    private func focusTerminal(_ terminal: NSView) {
        terminal.window?.makeFirstResponder(terminal)
    }

    private func syncVisibility() {
        for session in sessions {
            session.activity.setVisible(session.id == selection)
        }
    }

    private func addSession() {
        let session = TerminalSession(
            title: "tab \(sessions.count + 1)",
            fontSize: fontSize,
            activity: activityFiles.makeActivity(
                recorder: Bundle.main.url(forAuxiliaryExecutable: "CafecitoRecorder"),
                settings: captureSettings,
            ),
            branch: TabBranch(),
        )
        session.branch.start { [weak view = session.view] in view?.process.shellPid ?? 0 }
        session.activity.watchClaude { [weak view = session.view] in view?.process.shellPid ?? 0 }
        let tab = session.id
        notifier.observe(
            session.activity,
            isInForeground: { [weak view = session.view] in
                NSApp.isActive && view?.window?.occlusionState.contains(.visible) == true && selection == tab
            },
            select: { selection = tab },
        )
        sessions.append(session)
        selection = session.id
        syncVisibility()
    }
}

#Preview {
    ContentView(captureSettings: CaptureSettings(), dataRetention: DataRetention(), notifier: AttentionNotifier(center: SystemNotificationCenter()))
}
