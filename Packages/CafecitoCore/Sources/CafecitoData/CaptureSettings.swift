import CafecitoCore
import Foundation
import Observation

public struct CaptureFailure: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let message: String
}

@MainActor
@Observable
public final class CaptureSettings {
    private struct Tab {
        weak var activity: TabActivity?
    }

    private var tabs: [Tab] = []

    public var failures: [CaptureFailure] {
        activities.compactMap { activity in
            activity.captureState.failureMessage.map { CaptureFailure(id: activity.id, message: $0) }
        }
    }

    private var activities: [TabActivity] {
        tabs.compactMap(\.activity)
    }

    public init() {}

    func add(_ activity: TabActivity) {
        activity.onRelease = { [weak self] in self?.removeReleasedTabs() }
        removeReleasedTabs()
        tabs.append(Tab(activity: activity))
    }

    private func removeReleasedTabs() {
        tabs.removeAll { $0.activity == nil }
    }
}
