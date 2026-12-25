import CafecitoCore
import CafecitoData
import SwiftUI

struct FleetScreen: View {
    let store: FleetStore
    let actions: WorktreeActionsStore
    let folder: URL?
    let defaultFolder: () -> URL
    let sessions: [TerminalSession]
    let openTab: (TerminalSession.ID) -> Void
    let openTerminal: (String) -> Void

    @State private var addFolder: URL?
    @State private var addRepositoryPath = ""
    @FocusState private var gridFocused: Bool
    @State private var focusedID: String?
    @State private var columnCount = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let minimumItemWidth: CGFloat = 300
    private static let spacing: CGFloat = 14
    private static let padding: CGFloat = 16

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: Self.minimumItemWidth, maximum: 460), spacing: Self.spacing)]
    }

    private var repositoryFolder: URL { folder ?? defaultFolder() }

    private var liveTabs: [FleetTab] {
        sessions.compactMap { session in
            guard let directory = session.currentDirectory else { return nil }
            return FleetTab(
                id: session.id,
                title: session.title,
                directory: directory.path,
                agent: session.activity.card.state,
            )
        }
    }

    var body: some View {
        let model = FleetScreenModel(
            state: store.state,
            liveTabs: liveTabs,
            isRefreshing: store.isRefreshing,
            now: Date(),
        )
        VStack(alignment: .leading, spacing: 12) {
            header(model)
                .padding([.horizontal, .top], Self.padding)
            if let report = actions.report {
                HStack {
                    if report.isFailure {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Warning")
                    }
                    Text(report.text)
                        .textSelection(.enabled)
                    Spacer()
                    if let path = report.createdPath {
                        Button("Open Terminal Here") { openTerminal(path) }
                    }
                    Button("Dismiss", action: actions.dismissReport)
                }
                .padding(.horizontal, Self.padding)
            }
            switch model.content {
            case .loading:
                Group {
                    if reduceMotion {
                        Text("Loading worktrees…")
                            .foregroundStyle(.secondary)
                    } else {
                        ProgressView("Loading worktrees")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .message(let title, let detail, let canRetry):
                VStack {
                    ContentUnavailableView(
                        title,
                        systemImage: "arrow.triangle.branch",
                        description: Text(detail),
                    )
                    if canRetry {
                        Button("Retry") { store.refresh(tabs: liveTabs) }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .cards(let cards):
                grid(cards, emptyNote: model.emptyNote)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .disabled(actions.isRunning)
        .task(id: folder) { store.load(folder: repositoryFolder, tabs: liveTabs) }
        .onAppear { updateRefreshAction() }
        .onChange(of: liveTabs) { updateRefreshAction() }
        .sheet(isPresented: Binding(
            get: { addFolder != nil },
            set: { if !$0 { addFolder = nil } },
        )) {
            if let addFolder {
                NewWorktreeSheet(store: actions, folder: addFolder, repositoryPath: addRepositoryPath) {
                    self.addFolder = nil
                }
            }
        }
        .sheet(item: Binding(
            get: { actions.pendingRemove },
            set: { if $0 == nil { actions.cancelRemove() } },
        )) { pending in
            RemoveWorktreeSheet(store: actions, confirmation: pending.confirmation, liveTabs: { liveTabs })
        }
        .sheet(item: Binding(
            get: { actions.pendingPrune },
            set: { if $0 == nil { actions.cancelPrune() } },
        )) { pending in
            PruneSheet(store: actions, confirmation: pending.confirmation)
        }
        .onDisappear { store.stop() }
    }

    private func updateRefreshAction() {
        let tabs = liveTabs
        actions.onChanged = { [store] in store.refresh(tabs: tabs) }
    }

    private func header(_ model: FleetScreenModel) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(model.repositoryName ?? "Worktrees")
                    .font(.headline)
                if let summary = model.summary {
                    Text(summary)
                        .foregroundStyle(.secondary)
                }
                if let note = model.hiddenNote {
                    Text(note)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(model.headerVoiceOver.isEmpty ? "Worktrees" : model.headerVoiceOver)
            Spacer()
            if actions.isRunning {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("Running worktree action")
            } else if model.isRefreshing {
                Group {
                    if reduceMotion {
                        Text("Refreshing…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                }
                .controlSize(.small)
                .accessibilityLabel("Refreshing worktrees")
            }
            let hasRepository = if case .cards = model.content { true } else { false }
            let canPrune = WorktreePrunePlan.canPrune(entries: store.state.entries)
            Button("New Worktree…", systemImage: "plus") {
                let folder = repositoryFolder
                addRepositoryPath = store.state.entries.first(where: \.isMain)?.path ?? folder.path
                actions.beginAdd(repositoryPath: addRepositoryPath)
                addFolder = folder
            }
            .disabled(!hasRepository || actions.isRunning)
            Button("Prune…", systemImage: "scissors") {
                let folder = repositoryFolder
                Task { await actions.requestPrune(folder: folder) }
            }
            .disabled(!hasRepository || !canPrune || actions.isRunning)
            .help(actions.isRunning ? "A Git write is running" : canPrune ? "Prune stale worktree records" : "No stale worktrees to prune")
            Button("Refresh", systemImage: "arrow.clockwise") {
                store.refresh(tabs: liveTabs)
            }
        }
    }

    private func grid(_ cards: [FleetCard], emptyNote: String?) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                if let emptyNote {
                    Text(emptyNote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Self.padding)
                }
                LazyVGrid(columns: columns, spacing: Self.spacing) {
                    ForEach(cards) { card in
                        FleetCardView(
                            card: card,
                            isFocused: focusedID == card.id && gridFocused,
                            openTab: openTab,
                            openTerminal: { openTerminal(card.entry.path) },
                            retry: { store.retry(path: card.entry.path, tabs: liveTabs) },
                            remove: {
                                let folder = repositoryFolder
                                Task { await actions.requestRemove(entry: card.entry, folder: folder) }
                            },
                            removeDisabledReason: WorktreeRemovePlan(entry: card.entry, isWriteRunning: actions.isRunning).refusal?.message,
                        )
                    }
                }
                .onGeometryChange(for: Int.self) { geometry in
                    GridFocus.columnCount(
                        width: Double(geometry.size.width),
                        minimumItemWidth: Double(Self.minimumItemWidth),
                        spacing: Double(Self.spacing),
                        padding: 0,
                    )
                } action: { columnCount = $0 }
                .padding(Self.padding)
            }
            .focusable()
            .focused($gridFocused)
            .focusEffectDisabled()
            .onKeyPress(.return) {
                guard !actions.isRunning else { return .ignored }
                guard let card = cards.first(where: { $0.id == focusedID }) ?? cards.first else {
                    return .ignored
                }
                if let tab = card.firstTab {
                    openTab(tab.id)
                } else if card.canOpenTerminal {
                    openTerminal(card.entry.path)
                } else {
                    return .ignored
                }
                return .handled
            }
            .onKeyPress(.leftArrow) { move(.left, in: cards) }
            .onKeyPress(.upArrow) { move(.up, in: cards) }
            .onKeyPress(.rightArrow) { move(.right, in: cards) }
            .onKeyPress(.downArrow) { move(.down, in: cards) }
            .onAppear {
                gridFocused = true
                updateFocus(in: cards)
            }
            .onChange(of: cards.map(\.id)) { updateFocus(in: cards) }
            .onChange(of: focusedID) {
                if let focusedID {
                    proxy.scrollTo(focusedID, anchor: nil)
                }
            }
        }
    }

    private func updateFocus(in cards: [FleetCard]) {
        if !cards.contains(where: { $0.id == focusedID }) {
            focusedID = cards.first?.id
        }
    }

    private func move(_ step: GridFocus.Step, in cards: [FleetCard]) -> KeyPress.Result {
        guard let current = cards.firstIndex(where: { $0.id == focusedID }) else {
            focusedID = cards.first?.id
            return cards.isEmpty ? .ignored : .handled
        }
        let next = GridFocus.move(from: current, by: step, count: cards.count, columns: columnCount)
        focusedID = cards[next].id
        return .handled
    }
}
