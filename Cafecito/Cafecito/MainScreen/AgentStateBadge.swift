import CafecitoCore
import SwiftUI

struct AgentStateBadge: View {
    let state: AgentCard.State

    var body: some View {
        Label(state.label, systemImage: state.symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(state.tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(state.tint.opacity(0.15), in: Capsule())
    }
}
