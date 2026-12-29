@testable import CafecitoCore
import Foundation
import Testing

private struct FixedTimeSource: TimeSource {
    let date: Date
    func now() -> Date { date }
}

@Test func `fixed time source returns its date`() {
    let date = Date(timeIntervalSince1970: 42)
    let source: TimeSource = FixedTimeSource(date: date)
    #expect(source.now() == date)
}
