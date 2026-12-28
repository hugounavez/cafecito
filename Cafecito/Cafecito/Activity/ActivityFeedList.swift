import CafecitoCore
import SwiftUI

struct ActivityFeedList: View {
    let rows: ActivityFeed.Rows
    @Binding var selection: ActivityFeed.Row.ID?
    let isFocused: FocusState<Bool>.Binding
    let showTerminal: () -> Void
    @State private var follow: FeedFollow

    init(
        rows: ActivityFeed.Rows,
        selection: Binding<ActivityFeed.Row.ID?>,
        isFocused: FocusState<Bool>.Binding,
        follow: FeedFollow = FeedFollow(),
        showTerminal: @escaping () -> Void,
    ) {
        self.rows = rows
        _selection = selection
        self.isFocused = isFocused
        self.showTerminal = showTerminal
        _follow = State(initialValue: follow)
    }

    var body: some View {
        ScrollViewReader { proxy in
            List(rows, selection: $selection) { row in
                FeedRowView(row: row, showTerminal: showTerminal)
            }
            .focused(isFocused)
            .accessibilityLabel("Activity")
            .onScrollGeometryChange(for: FeedFollow.Position.self) { geometry in
                FeedFollow.Position(
                    offset: geometry.contentOffset.y,
                    distanceToEnd: geometry.contentSize.height + geometry.contentInsets.bottom - geometry.visibleRect.maxY,
                )
            } action: { old, new in
                follow.moved(from: old, to: new)
                if follow.needsScrollToEnd(at: new) {
                    scrollToEnd(proxy)
                }
            }
            .onScrollGeometryChange(for: Double.self) { geometry in
                geometry.containerSize.height
            } action: { old, new in
                if new < old, !follow.isFollowing, let selection {
                    proxy.scrollTo(selection, anchor: .center)
                }
            }
            .onChange(of: selection) {
                if let selection {
                    follow.selected(isLatest: selection == rows.last?.id)
                }
            }
            .onChange(of: rows.last?.id) {
                if follow.isFollowing {
                    scrollToEnd(proxy)
                }
            }
            .task {
                await Task.yield()
                scrollToEnd(proxy)
            }
            .overlay(alignment: .bottom) {
                if !follow.isFollowing {
                    Button("Jump to Latest", systemImage: "arrow.down") {
                        follow.jumpToLatest()
                        scrollToEnd(proxy)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.downArrow, modifiers: .command)
                    .padding(8)
                }
            }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        guard let last = rows.last?.id else { return }
        proxy.scrollTo(last, anchor: .bottom)
    }
}
