import CafecitoCore
import SwiftUI

struct TimelineAxisView: View {
    let ticks: [TimelineTick]
    let trackWidth: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(ticks, id: \.secondsBeforeEnd) { tick in
                VStack(spacing: 3) {
                    Rectangle()
                        .fill(.secondary)
                        .frame(width: 1, height: 6)
                    Text(tick.label)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                .position(x: tick.position * trackWidth, y: 12)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 26)
        .accessibilityHidden(true)
    }
}
