import CafecitoCore
import Testing

@Suite("FeedFollow")
struct FeedFollowTests {
    @Test func `follows from the start`() {
        let follow = FeedFollow()
        #expect(follow.isFollowing)
        #expect(follow.needsScrollToEnd(at: position(0, 500)))
        #expect(!follow.needsScrollToEnd(at: position(500, 0)))
    }

    @Test func `scrolling up stops following`() {
        var follow = FeedFollow()
        follow.moved(from: position(500, 0), to: position(400, 100))
        #expect(!follow.isFollowing)
        #expect(!follow.needsScrollToEnd(at: position(400, 100)))
    }

    @Test func `layout jitter does not stop following`() {
        var follow = FeedFollow()
        follow.moved(from: position(500.2, 17), to: position(500, 17.2))
        #expect(follow.isFollowing)
    }

    @Test func `new rows below do not stop following`() {
        var follow = FeedFollow()
        follow.moved(from: position(500, 0), to: position(500, 60))
        #expect(follow.isFollowing)
        #expect(follow.needsScrollToEnd(at: position(500, 60)))
    }

    @Test func `a smaller view does not stop following`() {
        var follow = FeedFollow()
        follow.moved(from: position(500, 0), to: position(500, 200))
        #expect(follow.isFollowing)
    }

    @Test func `shorter content that moves the offset back does not stop following`() {
        var follow = FeedFollow()
        follow.moved(from: position(500, 0), to: position(300, 0))
        #expect(follow.isFollowing)
    }

    @Test(arguments: [16.0, 10, 0, -20])
    func `reaching the end follows again`(distance: Double) {
        var follow = stopped()
        follow.moved(from: position(400, 100), to: position(500, distance))
        #expect(follow.isFollowing)
    }

    @Test func `new rows do not move a reader who scrolled up`() {
        var follow = stopped()
        follow.moved(from: position(400, 100), to: position(400, 160))
        #expect(!follow.isFollowing)
    }

    @Test func `scrolling down without reaching the end does not follow`() {
        var follow = stopped()
        follow.moved(from: position(400, 100), to: position(450, 50))
        #expect(!follow.isFollowing)
    }

    @Test func `jump to latest follows again`() {
        var follow = stopped()
        follow.jumpToLatest()
        #expect(follow.isFollowing)
    }

    @Test(arguments: [true, false])
    func `selecting an older row stops following`(isLatest: Bool) {
        var follow = FeedFollow()
        follow.selected(isLatest: isLatest)
        #expect(follow.isFollowing == isLatest)
    }

    private func stopped() -> FeedFollow {
        var follow = FeedFollow()
        follow.moved(from: position(500, 0), to: position(400, 100))
        return follow
    }

    private func position(_ offset: Double, _ distanceToEnd: Double) -> FeedFollow.Position {
        FeedFollow.Position(offset: offset, distanceToEnd: distanceToEnd)
    }
}
