import CafecitoCore
import Testing

@Suite("CaptureMode")
struct CaptureModeTests {
    @Test func `stored names do not change`() {
        #expect(CaptureMode.full.rawValue == "full")
        #expect(CaptureMode.metadataOnly.rawValue == "metadata")
        #expect(CaptureMode.off.rawValue == "off")
    }
}
