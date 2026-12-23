import CafecitoCore
import CafecitoData
import SwiftUI

struct TimelineScreen: View {
    let sessions: [TerminalSession]
    let clock: any TimeSource
    let openSession: (TerminalSession.ID) -> Void

    @State private var scale = TimelineScale.defaultWindow
    @State private var trackWidth: CGFloat = 600

    private let labelWidth: CGFloat = 150
    private let trackPadding: CGFloat = 20

    var body: some View {
        TimelineView(.periodic(from: .now, by: scale.refreshInterval(trackWidth: Double(trackWidth)))) { _ in
            let model = TimelineModel.following(
                tabs: sessions.map { TimelineTab(id: $0.id, title: $0.title, events: $0.activity.events) },
                scale: scale,
                clock: clock,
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
                if sessions.isEmpty {
                    ContentUnavailableView("No tabs", systemImage: "chart.bar.xaxis")
                } else if TimelineText.totalEvents(model.lanes) == 0 {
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
                                    now: model.window.end,
                                    labelWidth: labelWidth,
                                    trackWidth: trackWidth,
                                    trackPadding: trackPadding,
                                    open: { openSession(lane.tabID) },
                                )
                            }
                        }
                    }
                    Divider()
                    TimelineAxisView(ticks: model.ticks, trackWidth: trackWidth)
                        .onGeometryChange(for: CGFloat.self) { geometry in
                            geometry.size.width
                        } action: { trackWidth = $0 }
                        .padding(.horizontal, trackPadding)
                        .padding(.leading, labelWidth)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
