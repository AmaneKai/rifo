// AppKit rather than Foundation: see ModelStoreTests.
import AppKit
import Testing

@testable import Rifo

struct SessionMarkerTests {
    private func temporaryMarker() -> SessionMarker {
        SessionMarker(
            path: NSTemporaryDirectory() + "rifo-test-\(UUID().uuidString)/rifo.running")
    }

    private func remove(_ marker: SessionMarker) {
        try? FileManager.default.removeItem(
            atPath: (marker.path as NSString).deletingLastPathComponent)
    }

    @Test func aRunThatDidNotEndIsReported() {
        let marker = temporaryMarker()
        defer { remove(marker) }
        let start = Date(timeIntervalSinceReferenceDate: 0)
        #expect(marker.begin(at: start) == nil)
        #expect(marker.begin(at: start + 60) == ISO8601DateFormatter().string(from: start))
        marker.end()
    }

    @Test func aRunThatEndedIsNot() {
        let marker = temporaryMarker()
        defer { remove(marker) }
        _ = marker.begin(at: Date())
        marker.end()
        #expect(marker.begin(at: Date()) == nil)
        marker.end()
    }

    @Test func nonUTF8MarkerStillReportsUncleanExit() throws {
        let marker = temporaryMarker()
        defer { remove(marker) }
        let directory = (marker.path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true)
        try Data([0xFF, 0xFE, 0x80]).write(to: URL(fileURLWithPath: marker.path))
        let now = Date(timeIntervalSinceReferenceDate: 120)
        #expect(marker.begin(at: now) != nil)
        let rewritten = try String(contentsOfFile: marker.path, encoding: .utf8)
        #expect(rewritten == ISO8601DateFormatter().string(from: now))
    }

    @Test func beginCreatesMissingParentDirectory() {
        let marker = temporaryMarker()
        defer { remove(marker) }
        let parent = (marker.path as NSString).deletingLastPathComponent
        #expect(!FileManager.default.fileExists(atPath: parent))
        #expect(marker.begin(at: Date()) == nil)
        #expect(FileManager.default.fileExists(atPath: marker.path))
    }

    @Test func endIsIdempotent() {
        let marker = temporaryMarker()
        defer { remove(marker) }
        marker.end()
        _ = marker.begin(at: Date())
        marker.end()
        marker.end()
        #expect(marker.begin(at: Date()) == nil)
    }
}
