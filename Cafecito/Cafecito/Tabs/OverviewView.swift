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
    @State private var quickLookOpen = false

    @State private var columnCount = 1

    private static let minimumItemWidth: CGFloat = 260
    private static let spacing: CGFloat = 14
    private static let padding: CGFloat = 16

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: Self.minimumItemWidth, maximum: 380), spacing: Self.spacing)]
    }

    var body: some View {
        let cards = sessions.map(\.activity.card)
        let items = cards.attentionOrder().map { Item(session: sessions[$0], card: cards[$0]) }
        let focusedItem = items.first { $0.id == focusedID }
        Group {
            if items.isEmpty {
                ContentUnavailableView(
                    "No tabs",
                    systemImage: "square.grid.2x2",
                    description: Text("Open a tab to see its agent here."),
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: Self.spacing) {
                            ForEach(items) { item in
                                AgentCardView(
                                    session: item.session,
                                    card: item.card,
                                    isFocused: focusedID == item.session.id && gridFocused,
                                    open: { openSession(item.session.id) },
                                    quickLook: {
                                        focusedID = item.id
                                        quickLookOpen = true
                                        gridFocused = true
                                    },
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
                        guard let id = items.first(where: { $0.session.id == focusedID })?.session.id ?? items.first?.session.id else {
                            return .ignored
                        }
                        openSession(id)
                        return .handled
                    }
                    .onKeyPress(keys: [.space], phases: .down) { _ in
                        guard focusedItem != nil else { return .ignored }
                        quickLookOpen.toggle()
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        guard quickLookOpen else { return .ignored }
                        quickLookOpen = false
                        return .handled
                    }
                    .onKeyPress(.leftArrow) { move(.left, in: items) }
                    .onKeyPress(.upArrow) { move(.up, in: items) }
                    .onKeyPress(.rightArrow) { move(.right, in: items) }
                    .onKeyPress(.downArrow) { move(.down, in: items) }
                    .onAppear {
                        gridFocused = true
                        focusedID = focusedID ?? items.first?.session.id
                    }
                    .onChange(of: focusedID) {
                        if let focusedID {
                            proxy.scrollTo(focusedID, anchor: nil)
                        }
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if quickLookOpen, let focusedItem {
                        QuickLookPanel(session: focusedItem.session) {
                            quickLookOpen = false
                        }
                        .padding(Self.padding)
                    }
                }
            }
        }
        .onChange(of: focusedItem?.id) {
            if focusedItem == nil {
                quickLookOpen = false
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func move(_ step: GridFocus.Step, in items: [Item]) -> KeyPress.Result {
        guard let current = items.firstIndex(where: { $0.session.id == focusedID }) else {
            focusedID = items.first?.session.id
            return items.isEmpty ? .ignored : .handled
        }
        let next = GridFocus.move(from: current, by: step, count: items.count, columns: columnCount)
        focusedID = items[next].session.id
        return .handled
    }
}
