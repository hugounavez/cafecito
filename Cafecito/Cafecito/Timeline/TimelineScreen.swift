import CafecitoCore
import CafecitoData
import SwiftUI

struct TimelineScreen: View {
    let sessions: [TerminalSession]
    let clock: any TimeSource
    let openSession: (TerminalSession.ID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale: TimelineScale
    @State private var follow: TimelineFollow
    @State private var trackWidth: CGFloat = 600

    private let labelWidth: CGFloat = 150
    private let trackPadding: CGFloat = 20

    init(sessions: [TerminalSession], clock: any TimeSource, openSession: @escaping (TerminalSession.ID) -> Void) {
        self.sessions = sessions
        self.clock = clock
        self.openSession = openSession
        let scale = TimelineScale.defaultWindow
        _scale = State(initialValue: scale)
        _follow = State(initialValue: TimelineFollow(
            now: clock.now(),
            span: scale.span,
            eventCount: 0,
            earliest: nil,
        ))
    }

    private static func tabs(for sessions: [TerminalSession]) -> [TimelineTab] {
        sessions.map { TimelineTab(id: $0.id, title: $0.title, events: $0.activity.events) }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: scale.refreshInterval(trackWidth: Double(trackWidth)))) { context in
            let tabs = Self.tabs(for: sessions)
            let history = TimelineTab.history(in: tabs)
            let now = clock.now()
            let model = TimelineModel(
                tabs: tabs,
                window: TimelineWindow(end: follow.windowEnd(at: now), scale: scale),
                trackWidth: trackWidth,
            )
            VStack(alignment: .leading, spacing: 12) {
                Picker("Time span", selection: $scale) {
                    ForEach(TimelineScale.pickerSpans, id: \.self) { span in
                        Text(span.pickerLabel).tag(span)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                TimelineLegendView(kinds: TimelineText.legendKinds(in: model.lanes))
                if !sessions.isEmpty {
                    controls(windowEnd: model.window.end)
                }
                if sessions.isEmpty {
                    ContentUnavailableView("No tabs", systemImage: "chart.bar.xaxis")
                } else if history.count == 0 {
                    ContentUnavailableView(
                        "No activity yet",
                        systemImage: "chart.bar.xaxis",
                        description: Text("Events from Claude Code in your tabs appear here."),
                    )
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(model.lanes) { lane in
                                TimelineLaneRow(
                                    lane: lane,
                                    now: now,
                                    labelWidth: labelWidth,
                                    trackWidth: trackWidth,
                                    trackPadding: trackPadding,
                                    open: { openSession(lane.tabID) },
                                )
                            }
                        }
                    }
                    Divider()
                    TimelineAxisView(ticks: model.ticks.map { $0.relative(to: now) }, trackWidth: trackWidth)
                        .onGeometryChange(for: CGFloat.self) { geometry in
                            geometry.size.width
                        } action: { trackWidth = $0 }
                        .padding(.horizontal, trackPadding)
                        .padding(.leading, labelWidth)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onAppear { follow.eventsChanged(count: history.count, earliest: history.earliest) }
            .onChange(of: context.date) { follow.tick(now: clock.now()) }
            .onChange(of: history) { _, history in
                follow.tick(now: clock.now())
                follow.eventsChanged(count: history.count, earliest: history.earliest)
            }
            .onChange(of: scale) {
                follow.tick(now: clock.now())
                follow.spanChanged(scale.span)
            }
            .onChange(of: follow.isFollowing) {
                AccessibilityNotification.Announcement(status(windowEnd: follow.windowEnd(at: clock.now()))).post()
            }
        }
    }

    private func status(windowEnd: Date) -> String {
        follow.statusLabel(timeText: windowEnd.formatted(
            date: Calendar.current.isDateInToday(windowEnd) ? .omitted : .abbreviated,
            time: .standard,
        ))
    }

    private func controls(windowEnd: Date) -> some View {
        HStack {
            Label(status(windowEnd: windowEnd), systemImage: follow.isFollowing ? "play.circle" : "pause.circle")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(status(windowEnd: windowEnd))
            Spacer()
            Button {
                navigate { follow.scrollEarlier() }
            } label: {
                Label("Earlier", systemImage: "chevron.left")
            }
            .disabled(!follow.canScrollEarlier)
            .accessibilityHint("Move the timeline back by half its time span")
            Button {
                navigate { follow.scrollLater() }
            } label: {
                Label("Later", systemImage: "chevron.right")
            }
            .disabled(!follow.canScrollLater)
            .accessibilityHint("Move the timeline forward by half its time span")
            if !follow.isFollowing {
                Button(follow.jumpTitle) {
                    navigate { follow.jump() }
                }
            }
        }
    }

    private func navigate(_ action: () -> Void) {
        withAnimation(reduceMotion ? nil : .easeInOut) {
            follow.tick(now: clock.now())
            action()
        }
    }
}
