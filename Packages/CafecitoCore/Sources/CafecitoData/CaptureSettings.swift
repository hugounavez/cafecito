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

    private static let defaultsKey = "captureMode"

    public var defaultMode: CaptureMode {
        didSet {
            defaults.set(defaultMode.rawValue, forKey: Self.defaultsKey)
            for activity in activities {
                activity.setDefaultCaptureMode(defaultMode)
            }
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    private var tabs: [Tab] = []

    public var failures: [CaptureFailure] {
        activities.compactMap { activity in
            activity.captureState.failureMessage.map { CaptureFailure(id: activity.id, message: $0) }
        }
    }

    public var overridingTabCount: Int {
        activities.count { $0.captureModeOverride != nil }
    }

    private var activities: [TabActivity] {
        tabs.compactMap(\.activity)
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Self.defaultsKey) == nil {
            defaultMode = .metadataOnly
        } else {
            defaultMode = CaptureMode(rawValue: defaults.string(forKey: Self.defaultsKey) ?? "") ?? .off
        }
    }

    func add(_ activity: TabActivity) {
        activity.onRelease = { [weak self] in self?.removeReleasedTabs() }
        removeReleasedTabs()
        tabs.append(Tab(activity: activity))
    }

    private func removeReleasedTabs() {
        tabs.removeAll { $0.activity == nil }
    }
}
