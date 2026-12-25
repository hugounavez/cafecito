import CafecitoCore
import Foundation
import Observation

@MainActor
@Observable
public final class CaptureSettings {
    private struct Tab {
        weak var activity: TabActivity?
    }

    private var tabs: [Tab] = []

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
