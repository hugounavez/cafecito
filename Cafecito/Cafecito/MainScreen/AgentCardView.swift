import CafecitoCore
import CafecitoData
import SwiftUI

struct AgentCardView: View {
    let session: TerminalSession
    let card: AgentCard
    let isFocused: Bool
    let open: () -> Void
    let quickLook: () -> Void

    private static let minHeight: CGFloat = 150

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(session.title)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Label(card.state.label, systemImage: card.state.symbol)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(card.state.tint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(card.state.tint.opacity(0.15), in: Capsule())
                }
                if let head = session.branch.head {
                    BranchLabel(head: head)
                }
                if let action = card.latestAction {
                    Text(action)
                        .font(.system(.callout, design: .monospaced))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                HStack {
                    if card.subagentCount > 0 {
                        Label("^[\(card.subagentCount) subagent](inflect: true)", systemImage: "person.2")
                        .font(.caption)
                    }
                    Spacer()
                    if let date = card.lastEventAt {
                        Text(date, style: .relative)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: Self.minHeight)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .leading) {
                if card.state.needsAttention {
                    UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10)
                        .fill(card.state.tint)
                        .frame(width: 4)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isFocused ? Color.accentColor : .clear, lineWidth: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Quick Look", systemImage: "eye", action: quickLook)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityAction(named: "Quick Look", quickLook)
    }

    private var accessibilitySummary: String {
        var parts = [session.title, card.state.label]
        if let head = session.branch.head { parts.append(head.summary) }
        if let action = card.latestAction { parts.append(action) }
        if card.subagentCount > 0 { parts.append("\(card.subagentCount) running subagents") }
        if let date = card.lastEventAt { parts.append("last event \(date.formatted(.relative(presentation: .named)))") }
        return parts.joined(separator: ", ")
    }
}
