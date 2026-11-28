import Foundation
import Testing
@testable import CafecitoCore

private struct FixedTimeSource: TimeSource {
    let date: Date
    func now() -> Date { date }
}

@Test func fixedTimeSourceReturnsItsDate() {
    let date = Date(timeIntervalSince1970: 42)
    let source: TimeSource = FixedTimeSource(date: date)
    #expect(source.now() == date)
}
