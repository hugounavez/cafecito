import CafecitoCore
import CafecitoData
import SwiftTerm
import SwiftUI

@Observable
final class SessionStore {
    struct WorktreeChoice: Identifiable {
        let id = UUID()
        let worktrees: [Worktree]
        let currentFolder: URL
    }

    private(set) var sessions: [TerminalSession] = []
    private(set) var failure: String?
    private(set) var shellNotice: String?
    private(set) var restoreNotice: String?
    private var didRestore = false
    private var isRestoring = true
    private var dismissedShellNotice: String?
    private(set) var pendingClose: TerminalSession?
    private(set) var isListingWorktrees = false
    private(set) var worktreeChoice: WorktreeChoice?
    private var tabs = TabSelection<TerminalSession.ID>()
    private let layoutStore: TabLayoutStore
    @ObservationIgnored private var layoutPoll: Task<Void, Never>?
    private let activityFiles: ActivityFiles
    private let dataRetention: DataRetention
    private let notifier: AttentionNotifier
    private let defaults: UserDefaults
    private let shellLauncher: ShellLauncher
    private let worktreeLister: WorktreeLister
    private let droppedImages: DroppedImageStore
    private let hasRunningChild: (TerminalSession) -> Bool

    init(
        dataRetention: DataRetention,
        notifier: AttentionNotifier,
        layoutStore: TabLayoutStore,
        activityFiles: ActivityFiles = ActivityFiles(),
        defaults: UserDefaults = .standard,
        shellLauncher: ShellLauncher = ShellLauncher(plugin: Bundle.main.resourceURL?.appending(path: "claude-code", directoryHint: .isDirectory)),
        hasRunningChild: @escaping (TerminalSession) -> Bool = { ProcessTree.hasChild(below: $0.view.process.shellPid) },
        worktreeLister: WorktreeLister = WorktreeLister(runner: ProcessGitRunner()),
        droppedImages: DroppedImageStore = DroppedImageStore(),
    ) {
        self.layoutStore = layoutStore
        self.defaults = defaults
        self.shellLauncher = shellLauncher
        self.hasRunningChild = hasRunningChild
        self.activityFiles = activityFiles
        self.dataRetention = dataRetention
        self.notifier = notifier
        self.worktreeLister = worktreeLister
        self.droppedImages = droppedImages
        Task.detached { droppedImages.cleanUp() }
    }

    deinit {
        layoutPoll?.cancel()
    }

    var layoutFailure: String? { layoutStore.failure }

    func saveLayoutNow() {
        guard !isRestoring else { return }
        persistLayout()
        layoutStore.flushNow()
    }

    func dismissLayoutFailure() {
        layoutStore.dismissFailure()
    }

    var selection: TerminalSession.ID? {
        get { tabs.selected }
        set {
            tabs.selected = newValue
            failure = nil
            syncVisibility()
            persistLayout()
        }
    }

    var selectedSession: TerminalSession? {
        sessions.first { tabs.isSelected($0.id) }
    }

    func moveSessions(fromOffsets source: IndexSet, toOffset destination: Int) {
        sessions = sessions.moved(fromOffsets: source, toOffset: destination)
        tabs.move(fromOffsets: source, toOffset: destination)
        persistLayout()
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
        if sessions.isEmpty {
            layoutPoll?.cancel()
            layoutPoll = nil
        }
        persistLayout()
    }

    func addSessionInCurrentFolder(fontSize: Double) {
        guard let selected = selectedSession else {
            addSession(fontSize: fontSize)
            return
        }
        let current = ProcessDirectory.current(ofProcess: selected.view.process.shellPid)
        let resolved = NewTabDirectory.inCurrentFolder(of: current)
        failure = resolved.failure?.errorDescription
        openSession(fontSize: fontSize, directory: resolved.directory)
    }

    func dismissFailure() {
        failure = nil
    }

    func addSession(fontSize: Double) {
        failure = nil
        openDefaultSession(fontSize: fontSize)
    }

    func requestSession(fontSize: Double) {
        // Ignore extra presses while the request is pending so there is only one sheet and one decision.
        guard !isListingWorktrees, worktreeChoice == nil else { return }
        failure = nil
        let resolved = TerminalSetting.resolveFolder(configured: TerminalSetting.configuredFolder(in: defaults))
        isListingWorktrees = true
        Task { @MainActor [weak self, worktreeLister] in
            let result: Result<[Worktree], GitError>
            do throws(GitError) {
                result = .success(try await worktreeLister.worktrees(inFolder: resolved.directory))
            } catch {
                result = .failure(error)
            }
            guard let self else { return }
            isListingWorktrees = false
            switch NewTabWorktreeDecision.decide(result) {
            case .openNow:
                appendFailure(resolved.notice)
                openSession(fontSize: fontSize, directory: resolved.directory)
            case let .openWithNotice(notice):
                appendFailure(resolved.notice)
                appendFailure(notice)
                openSession(fontSize: fontSize, directory: resolved.directory)
            case let .ask(worktrees):
                worktreeChoice = WorktreeChoice(worktrees: worktrees, currentFolder: resolved.directory)
            }
        }
    }

    func chooseWorktree(_ worktree: Worktree, fontSize: Double) {
        guard let choice = worktreeChoice, choice.worktrees.contains(worktree), worktree.unavailableReason == nil else { return }
        worktreeChoice = nil
        let path = WorktreeStartFolder.startFolder(
            choosing: worktree.path,
            currentFolder: choice.currentFolder.path,
            worktreePaths: choice.worktrees.map(\.path),
        )
        openSession(fontSize: fontSize, inWorktree: worktree.path, startingAt: path)
    }

    // Opens a tab in a worktree's folder without asking, for callers that already know the worktree.
    func openSession(fontSize: Double, inWorktree worktreePath: String, startingAt startPath: String? = nil) {
        let path = startPath ?? worktreePath
        var resolved = NewTabDirectory.inCurrentFolder(of: URL(filePath: path, directoryHint: .isDirectory))
        if resolved.failure != nil, path != worktreePath {
            resolved = NewTabDirectory.inCurrentFolder(of: URL(filePath: worktreePath, directoryHint: .isDirectory))
        }
        appendFailure(resolved.failure?.errorDescription)
        openSession(fontSize: fontSize, directory: resolved.directory)
    }

    // Checks the file system, so call it from a task, never while rendering.
    var defaultFleetFolder: URL {
        TerminalSetting.resolveFolder(configured: TerminalSetting.configuredFolder(in: defaults)).directory
    }

    func cancelWorktreeChoice() {
        worktreeChoice = nil
    }

    func restoreTabs(fontSize: Double) {
        guard sessions.isEmpty, !didRestore else { return }
        didRestore = true
        isRestoring = true
        defer {
            isRestoring = false
            persistLayout()
        }
        switch layoutStore.load() {
        case .firstLaunch:
            addSession(fontSize: fontSize)
        case let .damaged(reason):
            restoreNotice = reason
            addSession(fontSize: fontSize)
        case let .restored(layout, notices):
            var messages = notices
            for tab in layout.tabs {
                let resolved = TabRestoreDirectory.resolve(path: tab.directory, tabName: tab.name)
                if let notice = resolved.notice {
                    messages.append(notice)
                }
                openSession(fontSize: fontSize, directory: resolved.directory, id: tab.id, customName: tab.customName)
            }
            if sessions.isEmpty {
                addSession(fontSize: fontSize)
            } else {
                tabs.selected = layout.selected ?? sessions.first?.id
                syncVisibility()
            }
            restoreNotice = messages.isEmpty ? nil : messages.joined(separator: "\n")
        }
    }

    func dismissRestoreNotice() {
        restoreNotice = nil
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
            session = openDefaultSession(fontSize: fontSize)
        }
        guard let input = ClaudeCommand.terminalInput(
            isWrapped: session.isWrapped,
            pluginDirectory: shellLauncher.pluginDirectory,
        ) else {
            appendFailure("Could not build the Claude command.")
            return
        }
        guard let process = session.view.process else {
            appendFailure("Could not send the Claude command to the terminal.")
            return
        }
        process.send(data: Array(input.utf8)[...]) { [weak self] result in
            if case .failure = result {
                Task { @MainActor in
                    self?.appendFailure("Could not send the Claude command to the terminal.")
                }
            }
        }
    }

    @discardableResult
    private func openDefaultSession(fontSize: Double) -> TerminalSession {
        let resolved = TerminalSetting.resolveFolder(configured: TerminalSetting.configuredFolder(in: defaults))
        appendFailure(resolved.notice)
        return openSession(fontSize: fontSize, directory: resolved.directory)
    }

    private func appendFailure(_ notice: String?) {
        guard let notice else { return }
        if let failure {
            guard !failure.components(separatedBy: "\n").contains(notice) else { return }
            self.failure = failure + "\n" + notice
        } else {
            failure = notice
        }
    }

    @discardableResult
    private func openSession(
        fontSize: Double,
        directory: URL,
        id: UUID = UUID(),
        customName: String? = nil,
    ) -> TerminalSession {
        let resolved = TerminalSetting.resolveShell(configured: TerminalSetting.configuredShell(in: defaults))
        appendFailure(resolved.notice)
        let launch = shellLauncher.launch(shell: resolved.path, wrapsClaude: ClaudeWrapperSetting.isEnabled(in: defaults))
        showShellNotice(launch.notice)
        let session = TerminalSession(
            customName: customName,
            fontSize: fontSize,
            activity: activityFiles.makeActivity(for: id),
            branch: TabBranch(),
            directory: directory,
            shell: resolved.path,
            shellEnvironment: launch.environment,
            userEnvironment: UserEnvironment.entries(in: defaults),
        )
        session.view.imageStore = droppedImages
        session.view.onImageDropFailure = { [weak self] message in self?.appendFailure(message) }
        if session.isWrapped {
            Task { [weak activity = session.activity] in
                let path = await LoginShellPath().path(
                    shell: resolved.path,
                    fallback: LoginShellPath.fallback,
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
        persistLayout()
        startLayoutPoll()
        return session
    }

    func rename(_ session: TerminalSession, to input: String) {
        session.customName = TabTitle.customName(from: input)
        persistLayout()
    }

    private func refreshDirectories() {
        for session in sessions {
            if let directory = ProcessDirectory.current(ofProcess: session.view.process.shellPid),
               directory != session.currentDirectory {
                session.currentDirectory = directory
            }
        }
    }

    private func persistLayout() {
        guard !isRestoring else { return }
        refreshDirectories()
        let layout = TabLayout(
            tabs: sessions.map { session in
                TabLayout.Tab(
                    id: session.id,
                    name: session.title,
                    directory: session.currentDirectory?.path,
                    customName: session.customName,
                )
            },
            selected: tabs.selected,
        )
        layoutStore.save(layout)
    }

    private func startLayoutPoll() {
        guard layoutPoll == nil else { return }
        layoutPoll = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    return
                }
                guard let self else { return }
                persistLayout()
            }
        }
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
