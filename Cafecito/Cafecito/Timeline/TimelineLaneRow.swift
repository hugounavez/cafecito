import CafecitoCore
import SwiftUI

struct TimelineLaneRow: View {
    let lane: TimelineLane
    let now: Date
    let labelWidth: CGFloat
    let trackWidth: CGFloat
    let trackPadding: CGFloat
    let open: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button(action: open) {
                Label(lane.title, systemImage: "terminal")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open \(lane.title)")
            .accessibilityLabel("Open terminal tab \(lane.title)")
            .frame(width: labelWidth, height: 44)

            VStack(alignment: .leading, spacing: 2) {
                ZStack(alignment: .topLeading) {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 22))
                        path.addLine(to: CGPoint(x: trackWidth, y: 22))
                    }
                    .stroke(.secondary, style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                    .accessibilityHidden(true)
                    ForEach(lane.markers) { marker in
                        markerView(marker)
                            .position(x: marker.position * trackWidth, y: 22)
                    }
                }
                .frame(height: 44)
                if let outside = TimelineText.outsideWindow(lane) {
                    Label {
                        Text(outside)
                    } icon: {
                        if lane.earlierCount > 0 { Image(systemName: "arrow.left") }
                        if lane.laterCount > 0 { Image(systemName: "arrow.right") }
                        if lane.earlierCount == 0, lane.laterCount == 0 {
                            Image(systemName: "clock.badge.questionmark")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, trackPadding)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(TimelineText.laneSummary(lane, now: now))
    }

    private func markerView(_ marker: TimelineMarker) -> some View {
        Image(systemName: marker.kind.symbolName)
            .foregroundStyle(marker.kind.colorToken.color)
            .font(.caption)
            .frame(width: 22, height: 22)
            .background(.background, in: RoundedRectangle(cornerRadius: 5))
            .overlay(alignment: .bottom) {
                if marker.isCluster {
                    Text("\(marker.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 3)
                        .background(.background, in: Capsule())
                        .offset(y: 10)
                }
            }
            .help(TimelineText.markerHelp(marker))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(TimelineText.markerDescription(marker, now: now))
    }
}
