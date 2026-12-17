// AppKit rather than Foundation: see ModelStoreTests.
import AppKit
import Testing

@testable import Rifo

struct SessionMarkerTests {
    private let marker = SessionMarker(
        path: NSTemporaryDirectory() + "rifo-test-\(UUID().uuidString)/rifo.running")

    @Test func aRunThatDidNotEndIsReported() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        #expect(marker.begin(at: start) == nil)
        #expect(marker.begin(at: start + 60) == ISO8601DateFormatter().string(from: start))
        marker.end()
    }

    @Test func aRunThatEndedIsNot() {
        _ = marker.begin(at: Date())
        marker.end()
        #expect(marker.begin(at: Date()) == nil)
        marker.end()
    }
}
