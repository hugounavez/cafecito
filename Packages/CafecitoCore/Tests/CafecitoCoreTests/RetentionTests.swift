import CafecitoCore
import Foundation
import Testing

@Suite("Retention")
struct RetentionTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let all = Set(TabFile.Kind.allCases)

    @Test(arguments: TabFile.Kind.allCases)
    func `a tab file name reads back`(kind: TabFile.Kind) {
        let file = TabFile(tab: UUID(), kind: kind)

        #expect(TabFile(name: file.name) == file)
    }

    @Test(arguments: [
        "",
        "notes.jsonl",
        "E621E1F8-C36C-495A-93FC-0C247A3E6E5F",
        "e621e1f8-c36c-495a-93fc-0c247a3e6e5f.jsonl",
        "E621E1F8-C36C-495A-93FC-0C247A3E6E5F.json",
        "E621E1F8-C36C-495A-93FC-0C247A3E6E5F.JSONL",
        "E621E1F8-C36C-495A-93FC-0C247A3E6E5F.jsonl.bak",
        "copy of E621E1F8-C36C-495A-93FC-0C247A3E6E5F.jsonl",
        ".E621E1F8-C36C-495A-93FC-0C247A3E6E5F.jsonl",
        "../E621E1F8-C36C-495A-93FC-0C247A3E6E5F.jsonl",
    ])
    func `other names are not tab files`(name: String) {
        #expect(TabFile(name: name) == nil)
    }

    @Test func `never has no maximum age`() {
        #expect(RetentionPeriod.never.maximumAge == nil)
        #expect(RetentionPeriod.oneDay.maximumAge == 86_400)
        #expect(RetentionPeriod.oneWeek.maximumAge == 604_800)
        #expect(RetentionPeriod.thirtyDays.maximumAge == 2_592_000)
    }

    @Test func `everything keeps the capture mode and lock of a live tab`() {
        let kinds = DeletionRule.everything.kinds(toDeleteFrom: all, isLive: true, lastModified: now, now: now)

        #expect(kinds == [.events, .failure])
    }

    @Test func `everything removes a closed tab with its lock last`() {
        let kinds = DeletionRule.everything.kinds(toDeleteFrom: all, isLive: false, lastModified: now, now: now)

        #expect(kinds == [.capture, .events, .failure, .lock])
    }

    @Test(arguments: [(99.0, false), (100.0, true), (101.0, true), (-500.0, false)])
    func `idle removes a closed tab once it is old enough`(age: TimeInterval, deleted: Bool) {
        let kinds = DeletionRule.idle(atLeast: 100).kinds(
            toDeleteFrom: all,
            isLive: false,
            lastModified: now.addingTimeInterval(-age),
            now: now,
        )

        #expect(kinds.isEmpty != deleted)
    }

    @Test func `idle never removes a live tab`() {
        let kinds = DeletionRule.idle(atLeast: 100).kinds(
            toDeleteFrom: all,
            isLive: true,
            lastModified: .distantPast,
            now: now,
        )

        #expect(kinds.isEmpty)
    }
}
