import CafecitoCore
import Foundation
import Testing

struct DroppedImagePolicyTests {
    private var now: Date { Date(timeIntervalSince1970: 1_798_000_000) }

    private let ownedName = "cafecito-drop-20261223T042640Z-123E4567-E89B-12D3-A456-426614174000.png"

    private func uuid(_ id: Int) -> UUID {
        UUID(uuidString: "123E4567-E89B-12D3-A456-\(String(format: "%012lX", id))") ?? UUID()
    }

    private func name(_ age: TimeInterval, id: Int) -> String {
        DroppedImagePolicy.fileName(date: now.addingTimeInterval(-age), id: uuid(id))
    }

    private func file(_ age: TimeInterval, id: Int) -> DroppedImagePolicy.File {
        DroppedImagePolicy.File(name: name(age, id: id), modified: now.addingTimeInterval(-age))
    }

    @Test func `names a drop with a UTC timestamp and UUID`() throws {
        let id = try #require(UUID(uuidString: "123E4567-E89B-12D3-A456-426614174000"))
        let name = DroppedImagePolicy.fileName(date: Date(timeIntervalSince1970: 1_798_000_000), id: id)
        #expect(name == ownedName)
    }

    @Test func `recognizes a name it generated`() throws {
        let id = try #require(UUID(uuidString: "123E4567-E89B-12D3-A456-426614174000"))
        #expect(DroppedImagePolicy.isOwned(DroppedImagePolicy.fileName(date: now, id: id)))
    }

    @Test(arguments: [
        "notes.txt",
        "cafecito-drop-.png",
        "cafecito-drop-20261223T042640Z-123E4567-E89B-12D3-A456-426614174000.png.tmp",
        "cafecito-drop-20261223T042640Z-123e4567-e89b-12d3-a456-426614174000.png",
        "cafecito-drop-20261223T042640Z-123E4567-E89B-12D3-A456-426614174000.PNG",
        "drop-20261223T042640Z-123E4567-E89B-12D3-A456-426614174000.png",
        "",
        "/cafecito-drop-20261223T042640Z-123E4567-E89B-12D3-A456-426614174000.png",
        "cafecito-drop-20261323T042640Z-123E4567-E89B-12D3-A456-426614174000.png",
    ])
    func `rejects a name it did not generate`(name: String) {
        #expect(!DroppedImagePolicy.isOwned(name))
    }

    @Test(arguments: [0.0, 82800.0, 86400.0, 86401.0])
    func `applies the 24 hour age limit`(age: TimeInterval) {
        let doomed = DroppedImagePolicy.filesToDelete([file(age, id: 0)], now: now)
        #expect(doomed.count == (age > DroppedImagePolicy.maximumAge ? 1 : 0))
    }

    @Test(arguments: ["notes.txt", "x.png"])
    func `never deletes files it does not own`(name: String) {
        let foreign = DroppedImagePolicy.File(name: name, modified: now.addingTimeInterval(-48 * 60 * 60))
        #expect(DroppedImagePolicy.filesToDelete([foreign], now: now).isEmpty)
    }

    @Test func `deletes all but the newest 50 files`() {
        let files = (0 ..< 60).map { file(TimeInterval($0), id: $0) }
        let doomed = DroppedImagePolicy.filesToDelete(files, now: now)
        #expect(doomed == (50 ..< 60).map { name(TimeInterval($0), id: $0) }.sorted())
    }

    @Test func `combines the age limit with the count limit`() {
        var files = (0 ..< 52).map { file(TimeInterval($0), id: $0) }
        files += (52 ..< 55).map { file(25 * 60 * 60, id: $0) }
        let expected = [
            name(50, id: 50),
            name(51, id: 51),
            name(25 * 60 * 60, id: 52),
            name(25 * 60 * 60, id: 53),
            name(25 * 60 * 60, id: 54),
        ].sorted()
        #expect(DroppedImagePolicy.filesToDelete(files, now: now) == expected)
    }

    @Test func `keeps a file dated in the future`() {
        #expect(DroppedImagePolicy.filesToDelete([file(-60, id: 0)], now: now).isEmpty)
    }

    @Test func `returns doomed names in sorted order`() {
        let files = (0 ..< 60).map { file(TimeInterval($0), id: $0) }
        let doomed = DroppedImagePolicy.filesToDelete(files, now: now)
        #expect(doomed == doomed.sorted())
    }

    @Test func `deletes nothing when there are no files`() {
        #expect(DroppedImagePolicy.filesToDelete([], now: now).isEmpty)
    }

    @Test func `accepts a file at exactly the byte limit`() {
        #expect(DroppedImagePolicy.check(byteCount: DroppedImagePolicy.maximumBytes) == nil)
    }

    @Test func `rejects a file above the byte limit`() {
        #expect(DroppedImagePolicy.check(byteCount: DroppedImagePolicy.maximumBytes + 1) == .tooLargeFile(bytes: DroppedImagePolicy.maximumBytes + 1))
    }

    @Test func `accepts an image at exactly the pixel limit`() {
        #expect(DroppedImagePolicy.check(width: 8000, height: 8000) == nil)
    }

    @Test(arguments: [(8001, 8001), (Int.max, 2), (2, Int.max)])
    func `rejects images above the pixel limit or overflowing`(width: Int, height: Int) {
        #expect(DroppedImagePolicy.check(width: width, height: height) == .tooLargeImage(width: width, height: height))
    }

    @Test func `describes every error`() {
        let errors: [DroppedImageError] = [
            .tooLargeFile(bytes: 60_000_000),
            .tooLargeImage(width: 9000, height: 9000),
            .unreadable,
            .cannotSave("disk full"),
        ]
        for error in errors {
            #expect(error.errorDescription?.isEmpty == false)
        }
    }

    @Test func `cannotSave includes its reason`() {
        let error = DroppedImageError.cannotSave("disk full")
        #expect(error.errorDescription?.contains("disk full") == true)
    }
}
