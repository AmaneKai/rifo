import AppKit
import Testing

@testable import Rifo

struct WindowRegistryTests {
    private func dummyWindow(id: WindowID) -> AXWindow {
        AXWindow(element: AXUIElementCreateApplication(getpid()), id: id, pid: getpid())
    }

    @Test func addTabWindowAndRemove() {
        var registry = WindowRegistry()
        let window = dummyWindow(id: "101")
        registry.add(window, bundleID: "com.example.app", app: "Example", title: "Initial")

        #expect(registry.contains("101"))
        #expect(Array(registry.ids) == ["101"])
        #expect(
            registry.tabWindow("101", screenNumber: 2)
                == Window(
                    id: "101", bundleID: "com.example.app", app: "Example",
                    title: "Initial", screenNumber: 2))

        registry.remove("101")
        #expect(!registry.contains("101"))
        #expect(registry.tabWindow("101", screenNumber: 1) == nil)
    }

    @Test func refreshTitlePreservesCachedTitleOnNilAndUpdatesOnValue() {
        var registry = WindowRegistry()
        let window = dummyWindow(id: "202")
        registry.add(window, bundleID: "com.example.app", app: "Example", title: "Valid Title")

        registry.refreshTitle(of: "202")
        #expect(registry["202"]?.title == "Valid Title")

        registry.refreshTitle(of: "202") { _ in nil }
        #expect(registry["202"]?.title == "Valid Title")

        registry.refreshTitle(of: "202") { _ in "Updated Title" }
        #expect(registry["202"]?.title == "Updated Title")
    }

    @Test func windowServerParsesNormalLayerWindowsInOrder() {
        let validBounds = CGRect(x: 10, y: 20, width: 800, height: 600).dictionaryRepresentation
        let secondBounds = CGRect(x: 100, y: 50, width: 400, height: 300).dictionaryRepresentation
        let list: [[String: Any]] = [
            [
                kCGWindowLayer as String: 0,
                kCGWindowNumber as String: 11,
                kCGWindowBounds as String: validBounds as NSDictionary,
            ],
            [
                kCGWindowLayer as String: 25,
                kCGWindowNumber as String: 12,
                kCGWindowBounds as String: validBounds as NSDictionary,
            ],
            [
                kCGWindowLayer as String: 0,
                kCGWindowNumber as String: 0,
                kCGWindowBounds as String: validBounds as NSDictionary,
            ],
            [
                kCGWindowLayer as String: 0,
                kCGWindowNumber as String: 13,
            ],
            [
                kCGWindowLayer as String: 0,
                kCGWindowNumber as String: 14,
                kCGWindowBounds as String: secondBounds as NSDictionary,
            ],
        ]

        let parsed = WindowServer.windows(from: list)
        #expect(
            parsed == [
                OnScreenWindow(id: "11", frame: CGRect(x: 10, y: 20, width: 800, height: 600)),
                OnScreenWindow(id: "14", frame: CGRect(x: 100, y: 50, width: 400, height: 300)),
            ])
    }
}
