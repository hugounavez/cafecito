import CafecitoCore
import SwiftUI

struct FleetCardView: View {
    let card: FleetCard
    let isFocused: Bool
    let openTab: (UUID) -> Void
    let openTerminal: () -> Void
    let retry: () -> Void
    let remove: () -> Void
    let removeDisabledReason: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if card.entry.state == .loading {
                VStack(alignment: .leading, spacing: 6) {
                    name
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Worktree branch")
                        Text("Worktree status")
                    }
                    .font(.caption)
                    .redacted(reason: .placeholder)
                    Group {
                        if reduceMotion {
                            Text("Loading…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ProgressView()
                        }
                    }
                    .controlSize(.small)
                    .accessibilityLabel("Loading worktree")
                    removeButton
                }
                .accessibilityElement(children: .contain)
                .contextMenu { removeButton }
                .accessibilityLabel("Loading \(card.entry.displayName)")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    name
                    switch card.entry.state {
                    case .loaded:
                        loadedDetails
                    case .failed(let message):
                        flags
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .textSelection(.enabled)
                        Button("Retry", action: retry)
                    case .missing:
                        flags
                    case .loading:
                        EmptyView()
                    }
                    if card.entry.state != .missing {
                        ForEach(card.entry.tabs) { tab in
                            Button {
                                openTab(tab.id)
                            } label: {
                                HStack {
                                    Text(tab.title)
                                    if let state = tab.agent {
                                        AgentStateBadge(state: state)
                                            .accessibilityLabel(state.label)
                                    }
                                }
                            }
                            .controlSize(.small)
                            .buttonBorderShape(.capsule)
                        }
                    }
                    terminalButton
                    removeButton
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(card.voiceOver)
                .accessibilityActions {
                    if card.canOpenTerminal {
                        Button("Open Terminal Here", action: openTerminal)
                    }
                    if offersRemove, removeDisabledReason == nil {
                        Button("Remove Worktree…", role: .destructive, action: remove)
                    }
                    if let tab = card.firstTab {
                        Button("Open first tab") { openTab(tab.id) }
                    }
                }
                .contextMenu {
                    terminalButton
                    removeButton
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isFocused ? Color.accentColor : .clear, lineWidth: 2)
        }
        .contentShape(RoundedRectangle(cornerRadius: 10))
    }

    private var name: some View {
        HStack {
            Text(card.entry.displayName)
                .font(.headline)
            Spacer(minLength: 4)
            if card.entry.isMain {
                badge("Main", symbol: "star", tint: .secondary)
            }
            if card.entry.isCurrent {
                badge("Current", symbol: "location.circle", tint: .secondary)
            }
        }
    }

    private var loadedDetails: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(card.branchText, systemImage: "arrow.triangle.branch")
                .lineLimit(1)
                .truncationMode(.middle)
                .font(.caption)
                .foregroundStyle(.secondary)
            if card.showsClean {
                badge("Clean", symbol: "checkmark.circle", tint: .green)
            }
            ForEach(card.dirtyBadges, id: \.symbol) { item in
                badge(item.text, symbol: item.symbol, tint: .secondary)
            }
            if let tracking = card.trackingText {
                Label(tracking, systemImage: "arrow.up.arrow.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            flags
            if let commit = card.commitText {
                Text(commit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var flags: some View {
        ForEach(card.flags, id: \.symbol) { item in
            badge(item.text, symbol: item.symbol, tint: .orange)
        }
    }

    private var offersRemove: Bool {
        !card.entry.isMain && card.entry.worktree.head != .bare
    }

    @ViewBuilder
    private var removeButton: some View {
        if offersRemove {
            Button("Remove Worktree…", systemImage: "trash", role: .destructive, action: remove)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(removeDisabledReason != nil)
                .accessibilityLabel("Remove \(card.entry.displayName)")
                .help(removeDisabledReason ?? "Remove this worktree")
        }
    }

    private var terminalButton: some View {
        Button("Open Terminal Here", systemImage: "terminal", action: openTerminal)
            .disabled(card.openTerminalDisabledReason != nil)
            .help(card.openTerminalDisabledReason ?? "Open a new tab in this worktree")
    }

    private func badge(_ text: String, symbol: String, tint: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(0.15), in: Capsule())
    }
}
