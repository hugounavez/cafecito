import CafecitoCore
import CafecitoData
import SwiftTerm
import SwiftUI

struct ContentView: View {
    private let dataRetention: DataRetention
    private let notifier: AttentionNotifier
    @AppStorage("fontSize") private var fontSize = 13.0
    @State private var store: SessionStore
    @SceneStorage("showsActivityFeed") private var showsActivityFeed = true
    @State private var paneSwitchRequests = 0
    @FocusState private var isFeedFocused: Bool

    init(
        captureSettings: CaptureSettings,
        dataRetention: DataRetention,
        notifier: AttentionNotifier,
        activityFiles: ActivityFiles = ActivityFiles(),
    ) {
        self.dataRetention = dataRetention
        self.notifier = notifier
        _store = State(initialValue: SessionStore(
            captureSettings: captureSettings,
            dataRetention: dataRetention,
            notifier: notifier,
            activityFiles: activityFiles,
        ))
    }

    var body: some View {
        NavigationSplitView {
            List(
                store.sessions,
                selection: $store.selection,
            ) { session in
                SessionRow(session: session) { store.requestClose(session) }
            }
            .toolbar {
                Button(
                    "New Tab",
                    systemImage: "plus",
                    action: addSession,
                )
            }
        } detail: {
            if let session = store.selectedSession {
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
                            ActivityFeedView(activity: session.activity, isWrapped: session.isWrapped, isFocused: $isFeedFocused) {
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
                .focusedSceneValue(\.closeTab, { store.requestClose(session) })
                .onChange(of: paneSwitchRequests) {
                    switchPaneFocus(terminal: session.view)
                }
            } else {
                Text("Select a tab")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let message = store.failure {
                    CaptureFailureBanner(message: message, actionTitle: "Dismiss", retry: store.dismissFailure)
                }
                if let message = store.shellNotice {
                    CaptureFailureBanner(message: message, actionTitle: "Dismiss", retry: store.dismissShellNotice)
                }
                if let message = dataRetention.failure {
                    CaptureFailureBanner(message: message, actionTitle: "Dismiss", retry: dataRetention.dismissFailure)
                }
                if let message = notifier.failure {
                    CaptureFailureBanner(message: message, actionTitle: "Dismiss", retry: notifier.dismissFailure)
                }
            }
        }
        .focusedSceneValue(\.newTab, addSession)
        .focusedSceneValue(\.newTabInCurrentFolder, addSessionInCurrentFolder)
        .focusedSceneValue(\.runClaude, { store.runClaude(fontSize: fontSize) })
        .confirmationDialog(
            "A program is still running",
            isPresented: Binding(
                get: { store.pendingClose != nil },
                set: { if !$0 { store.cancelClose() } },
            ),
            titleVisibility: .visible,
            presenting: store.pendingClose,
        ) { _ in
            Button("Close Tab", role: .destructive, action: store.confirmClose)
            Button("Cancel", role: .cancel, action: store.cancelClose)
        } message: { session in
            Text("Closing \(session.title) will terminate the running program.")
        }
        .task { await notifier.refreshAuthorization() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await notifier.refreshAuthorization() }
        }
        .onAppear {
            dataRetention.startSchedule()
            if store.sessions.isEmpty {
                addSession()
            }
        }
    }

    private func switchPaneFocus(terminal: NSView) {
        switch PaneFocus.next(terminalIsFocused: terminal.window?.firstResponder === terminal) {
        case .feed:
            showsActivityFeed = true
            Task { isFeedFocused = true }
        case .terminal:
            focusTerminal(terminal)
        }
    }

    private func focusTerminal(_ terminal: NSView) {
        terminal.window?.makeFirstResponder(terminal)
    }

    private func addSession() {
        store.addSession(fontSize: fontSize)
    }

    private func addSessionInCurrentFolder() {
        store.addSessionInCurrentFolder(fontSize: fontSize)
    }
}

#Preview {
    ContentView(captureSettings: CaptureSettings(), dataRetention: DataRetention(), notifier: AttentionNotifier(center: SystemNotificationCenter()))
}
