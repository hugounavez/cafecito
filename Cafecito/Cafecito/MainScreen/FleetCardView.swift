import CafecitoCore
import SwiftUI

struct FleetCardView: View {
    let card: FleetCard
    let isFocused: Bool
    let openTab: (UUID) -> Void
    let openTerminal: () -> Void
    let retry: () -> Void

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
                }
                .accessibilityElement(children: .ignore)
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
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(card.voiceOver)
                .accessibilityActions {
                    if card.canOpenTerminal {
                        Button("Open Terminal Here", action: openTerminal)
                    }
                    if let tab = card.firstTab {
                        Button("Open first tab") { openTab(tab.id) }
                    }
                }
                .contextMenu { terminalButton }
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
