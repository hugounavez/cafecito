import CafecitoCore
import CafecitoData
import SwiftUI

struct OverviewView: View {
    private struct Item: Identifiable {
        let session: TerminalSession
        let card: AgentCard
        var id: TerminalSession.ID { session.id }
    }


    let sessions: [TerminalSession]
    let openSession: (TerminalSession.ID) -> Void
    @FocusState private var gridFocused: Bool
    @State private var focusedID: TerminalSession.ID?

    private let columns = [GridItem(.adaptive(minimum: 260, maximum: 380), spacing: 14)]

    var body: some View {
        let cards = sessions.map(\.activity.card)
        let items = cards.attentionOrder().map { Item(session: sessions[$0], card: cards[$0]) }
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "No tabs",
                    systemImage: "square.grid.2x2",
                    description: Text("Open a tab to see its agent here."),
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(items) { item in
                            AgentCardView(
                                session: item.session,
                                card: item.card,
                                isFocused: focusedID == item.session.id && gridFocused,
                            ) {
                                openSession(item.session.id)
                            }
                        }
                    }
                    .padding(16)
                }
                .focusable()
                .focused($gridFocused)
                .focusEffectDisabled()
                .onKeyPress(.return) {
                    guard let id = items.first(where: { $0.session.id == focusedID })?.session.id ?? items.first?.session.id else {
                        return .ignored
                    }
                    openSession(id)
                    return .handled
                }
                .onKeyPress(.leftArrow) { move(-1, in: items) }
                .onKeyPress(.upArrow) { move(-1, in: items) }
                .onKeyPress(.rightArrow) { move(1, in: items) }
                .onKeyPress(.downArrow) { move(1, in: items) }
                .onAppear {
                    gridFocused = true
                    focusedID = focusedID ?? items.first?.session.id
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func move(_ delta: Int, in items: [Item]) -> KeyPress.Result {
        guard let current = items.firstIndex(where: { $0.session.id == focusedID }) else {
            focusedID = items.first?.session.id
            return items.isEmpty ? .ignored : .handled
        }
        if items.indices.contains(current + delta) {
            focusedID = items[current + delta].session.id
        }
        return .handled
    }
}
