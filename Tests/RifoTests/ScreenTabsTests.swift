import Testing

@testable import Rifo

struct ScreenTabsTests {
    private func window(_ id: WindowID, screen: Int) -> Window {
        Window(id: id, bundleID: "id.\(id)", app: id, title: id, screenNumber: screen)
    }

    @Test func buildReturnsEmptyForNoWindows() {
        let built = ScreenTabs.build(
            [], splits: [], focusedID: nil, focusedScreen: nil, frontToBack: [])
        #expect(built.isEmpty)
    }

    @Test func buildGroupsBySortedScreenAndPicksSelectedWindow() throws {
        let windows = [
            window("c", screen: 2),
            window("a", screen: 1),
            window("d", screen: 2),
            window("b", screen: 1),
        ]
        let split = try #require(Split(ids: ["d", "c"], isStacked: true))
        let screens = ScreenTabs.build(
            windows, splits: [split], focusedID: "b", focusedScreen: 1,
            frontToBack: ["b", "d", "a", "c"])

        #expect(screens.map(\.screenNumber) == [1, 2])
        #expect(screens[0].isFocused)
        #expect(screens[0].holdsFocus)
        #expect(screens[0].selectedID == "b")
        #expect(screens[0].tabs.map(\.ids) == [["a"], ["b"]])

        #expect(!screens[1].isFocused)
        #expect(!screens[1].holdsFocus)
        #expect(screens[1].selectedID == "d")
        #expect(screens[1].tabs.map(\.ids) == [["d", "c"]])
    }

    @Test func unfocusedScreenWithUnrankedWindowsFallsBackToFirstMember() {
        let windows = [window("a", screen: 1), window("b", screen: 2)]
        let screens = ScreenTabs.build(
            windows, splits: [], focusedID: "a", focusedScreen: 1, frontToBack: ["a"])
        #expect(screens.count == 2)
        #expect(screens[1].selectedID == "b")
    }

    @Test func holdsFocusTracksWhetherFocusedWindowIsOnThatScreen() {
        let windows = [window("a", screen: 1), window("b", screen: 2)]
        let screens = ScreenTabs.build(
            windows, splits: [], focusedID: "floating", focusedScreen: 1,
            frontToBack: ["a", "b"])
        #expect(screens[0].isFocused && !screens[0].holdsFocus)
        #expect(!screens[1].isFocused && !screens[1].holdsFocus)

        let explicit = ScreenTabs(screenNumber: 1, tabs: [], selectedID: nil, isFocused: true)
        #expect(!explicit.holdsFocus)
    }
}
