import Testing

@testable import Rifo

struct TabTests {
    private func window(_ id: WindowID, app: String = "App", screen: Int = 1) -> Window {
        Window(id: id, bundleID: "id.\(id)", app: app, title: id, screenNumber: screen)
    }

    @Test func propertiesReflectSingleAndSplitTabs() {
        let single = Tab(members: [window("a", app: "Alacritty")])
        #expect(!single.isSplit)
        #expect(single.title == "Alacritty")
        #expect(single.contains("a") && !single.contains("b"))

        let split = Tab(
            members: [window("a", app: "Alacritty"), window("b", app: "Safari")],
            isStacked: true)
        #expect(split.isSplit)
        #expect(split.title == "Alacritty │ Safari")
        #expect(split.ids == ["a", "b"])
    }

    @Test func shownMemberSelectsMatchingOrFallsBackToFirst() {
        let first = window("a")
        let second = window("b")
        let tab = Tab(members: [first, second])
        #expect(tab.shownMember(selectedID: "b") == second)
        #expect(tab.shownMember(selectedID: "other") == first)
        #expect(tab.shownMember(selectedID: nil) == first)
        #expect(Tab(members: []).shownMember(selectedID: "a") == nil)
    }

    @Test func clickTargetCyclesSplitHalvesOrFocusesFirst() {
        let tab = Tab(members: [window("a"), window("b")])
        #expect(tab.clickTarget(selectedID: nil) == "a")
        #expect(tab.clickTarget(selectedID: "other") == "a")
        #expect(tab.clickTarget(selectedID: "a") == "b")
        #expect(tab.clickTarget(selectedID: "b") == "a")
    }

    @Test func clickTargetOnUnfocusedScreenFocusesShownMember() {
        let tab = Tab(members: [window("a"), window("b")])
        #expect(tab.clickTarget(selectedID: nil, isFocused: false) == "a")
        #expect(tab.clickTarget(selectedID: "other", isFocused: false) == "a")
        #expect(tab.clickTarget(selectedID: "a", isFocused: false) == "a")
        #expect(tab.clickTarget(selectedID: "b", isFocused: false) == "b")
    }

    @Test func siblingReturnsAdjacentMemberAndNilForZeroOrOutOfBounds() {
        let tab = Tab(members: [window("a"), window("b")])
        #expect(tab.sibling(of: "a", offset: 1) == "b")
        #expect(tab.sibling(of: "b", offset: -1) == "a")
        #expect(tab.sibling(of: "a", offset: -1) == nil)
        #expect(tab.sibling(of: "b", offset: 1) == nil)
        #expect(tab.sibling(of: "a", offset: 0) == nil)
        #expect(tab.sibling(of: "missing", offset: 1) == nil)
    }

    @Test func entryIDMatchesNavigationDirection() {
        let tab = Tab(members: [window("a"), window("b")])
        #expect(tab.entryID(movingBy: 1) == "a")
        #expect(tab.entryID(movingBy: 0) == "a")
        #expect(tab.entryID(movingBy: -1) == "b")
    }
}
