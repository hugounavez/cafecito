import CafecitoCore
import CafecitoData
import SwiftTerm
import SwiftUI

struct ContentView: View {
    private let dataRetention: DataRetention
    private let notifier: AttentionNotifier
    @AppStorage("fontSize") private var fontSize = 13.0
    @State private var store: SessionStore
    @State private var detailMode = DetailModeState()
    @State private var changes: ChangesStore
    @State private var worktreeActions: WorktreeActionsStore
    @State private var fleet = FleetStore()
    @SceneStorage("showsActivityFeed") private var showsActivityFeed = true
    @State private var paneSwitchRequests = 0
    @FocusState private var isFeedFocused: Bool

    init(
        dataRetention: DataRetention,
        notifier: AttentionNotifier,
        activityFiles: ActivityFiles = ActivityFiles(),
    ) {
        self.dataRetention = dataRetention
        self.notifier = notifier
        let queue = RepositoryWriteQueue()
        _changes = State(initialValue: ChangesStore(queue: queue))
        _worktreeActions = State(initialValue: WorktreeActionsStore(queue: queue))
        _store = State(initialValue: SessionStore(
            dataRetention: dataRetention,
            notifier: notifier,
            layoutStore: TabLayoutStore(),
            activityFiles: activityFiles,
        ))
    }

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(
                get: { detailMode.mode != .terminal ? nil : store.selection },
                set: {
                    guard detailMode.mode == .terminal || $0 != nil else { return }
                    store.selection = $0
                    detailMode.sidebarClicked()
                },
            )) {
                ForEach(store.sessions) { session in
                    SessionRow(
                        session: session,
                        onRename: { store.rename(session, to: $0) },
                        onClose: { store.requestClose(session) },
                    )
                }
                .onMove { store.moveSessions(fromOffsets: $0, toOffset: $1) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Button("New Tab", systemImage: "plus", action: addSession)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("New Tab")
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
        } detail: {
            if detailMode.mode == .overview {
                OverviewView(sessions: store.sessions) { id in
                    store.selection = id
                    detailMode.cardOpened()
                }
            } else if detailMode.mode == .timeline {
                TimelineScreen(sessions: store.sessions, clock: SystemTimeSource()) { id in
                    store.selection = id
                    detailMode.cardOpened()
                }
            } else if detailMode.mode == .fleet {
                FleetScreen(
                    store: fleet,
                    actions: worktreeActions,
                    folder: store.selectedSession?.currentDirectory,
                    defaultFolder: { store.defaultFleetFolder },
                    sessions: store.sessions,
                    openTab: { id in
                        store.selection = id
                        detailMode.cardOpened()
                    },
                    openTerminal: { path in
                        store.openSession(fontSize: fontSize, inWorktree: path)
                        detailMode.cardOpened()
                    },
                )
            } else if detailMode.mode == .changes {
                ChangesScreen(store: changes, folder: store.selectedSession?.currentDirectory)
            } else if let session = store.selectedSession {
                VStack(spacing: 0) {
                    HSplitView {
                        VStack(spacing: 0) {
                            if session.find.isVisible {
                                FindBar(find: session.find)
                            }
                            TerminalPane(session: session)
                                .padding(.horizontal, 12)
                                .background(Color(nsColor: session.view.nativeBackgroundColor))
                                .frame(minWidth: 320, maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .id(session.id)
                        .layoutPriority(1)
                        if showsActivityFeed {
                            ActivityFeedView(
                                activity: session.activity,
                                isWrapped: session.isWrapped,
                                isFocused: $isFeedFocused,
                                folder: session.currentDirectory,
                                openDiff: { openDiff($0, in: session) },
                            ) {
                                focusTerminal(session.view)
                            }
                            .id(session.id)
                            .frame(minWidth: 240, idealWidth: 300, maxWidth: 480, maxHeight: .infinity)
                        }
                    }
                }
                .toolbar {
                    Toggle("Activity", systemImage: "sidebar.trailing", isOn: $showsActivityFeed)
                        .help("Show or hide the activity pane")
                }
                .focusedSceneValue(\.paneSwitchRequests, $paneSwitchRequests)
                .focusedSceneValue(\.terminalFind, session.find)
                .focusedSceneValue(\.closeTab) { store.requestClose(session) }
                .onChange(of: paneSwitchRequests) {
                    switchPaneFocus(terminal: session.view)
                }
            } else {
                Text("Select a tab")
            }
        }
        .toolbar {
            ToolbarItem {
                Menu {
                    Picker("View mode", selection: Binding(
                        get: { detailMode.mode },
                        set: { detailMode.show($0) },
                    )) {
                        Label("Terminal", systemImage: "terminal")
                            .tag(DetailMode.terminal)
                        Label("Overview", systemImage: "square.grid.2x2")
                            .tag(DetailMode.overview)
                        Label("Timeline", systemImage: "chart.bar.xaxis")
                            .tag(DetailMode.timeline)
                        Label("Changes", systemImage: "plus.forwardslash.minus")
                            .tag(DetailMode.changes)
                        Label("Fleet", systemImage: "rectangle.3.group")
                            .tag(DetailMode.fleet)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("View", systemImage: "rectangle.3.group")
                }
                .help("Switch between Terminal, Overview, Timeline, Changes, and Fleet")
            }
        }
        .onChange(of: store.selection) { old, _ in
            let previousTabClosed = old.map { id in !store.sessions.contains { $0.id == id } } ?? false
            detailMode.selectionChanged(previousTabClosed: previousTabClosed)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let message = store.failure {
                    NoticeBanner(message: message, actionTitle: "Dismiss", retry: store.dismissFailure)
                }
                if let message = store.layoutFailure {
                    NoticeBanner(message: message, actionTitle: "Dismiss", retry: store.dismissLayoutFailure)
                }
                if let message = store.restoreNotice {
                    NoticeBanner(message: message, actionTitle: "Dismiss", retry: store.dismissRestoreNotice)
                }
                if let message = store.shellNotice {
                    NoticeBanner(message: message, actionTitle: "Dismiss", retry: store.dismissShellNotice)
                }
                if let message = dataRetention.failure {
                    NoticeBanner(message: message, actionTitle: "Dismiss", retry: dataRetention.dismissFailure)
                }
                if let message = notifier.failure {
                    NoticeBanner(message: message, actionTitle: "Dismiss", retry: notifier.dismissFailure)
                }
            }
        }
        .focusedSceneValue(\.newTab, addSession)
        .focusedSceneValue(\.newTabInCurrentFolder, addSessionInCurrentFolder)
        .focusedSceneValue(\.runClaude) {
            detailMode.show(.terminal)
            store.runClaude(fontSize: fontSize)
        }
        .sheet(item: Binding(
            get: { store.worktreeChoice },
            set: { if $0 == nil { store.cancelWorktreeChoice() } },
        )) { choice in
            WorktreePickerSheet(
                worktrees: choice.worktrees,
                currentFolder: choice.currentFolder,
                onChoose: { store.chooseWorktree($0, fontSize: fontSize) },
                onCancel: store.cancelWorktreeChoice,
            )
        }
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
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            store.saveLayoutNow()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await notifier.refreshAuthorization() }
        }
        .onAppear {
            dataRetention.startSchedule()
            store.restoreTabs(fontSize: fontSize)
        }
    }

    private func openDiff(_ path: GitPath, in session: TerminalSession) {
        guard let folder = session.currentDirectory else { return }
        detailMode.openChangesFromInspector(switchingTab: store.selection != session.id)
        store.selection = session.id
        changes.open(ChangesSelectionRequest(path: path), folder: folder)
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
        store.requestSession(fontSize: fontSize)
    }

    private func addSessionInCurrentFolder() {
        store.addSessionInCurrentFolder(fontSize: fontSize)
    }
}

#Preview {
    ContentView(dataRetention: DataRetention(), notifier: AttentionNotifier(center: SystemNotificationCenter()))
}
