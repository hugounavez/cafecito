import CafecitoCore
@testable import CafecitoData
import Foundation
import Testing

@MainActor
@Suite("CaptureSettings", .timeLimit(.minutes(1)))
struct CaptureSettingsTests {
    @Test func `does not keep closed tabs alive`() async throws {
        try await withTemporaryDirectory { directory in
            let settings = CaptureSettings()
            var activity: TabActivity? = ActivityFiles(directory: directory)
                .makeActivity(settings: settings)
            weak let released = activity

            activity = nil
            for _ in 0 ..< 300 where released != nil {
                try await Task.sleep(for: .milliseconds(10))
            }

            #expect(released == nil)
        }
    }
}
