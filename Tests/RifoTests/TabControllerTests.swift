import AppKit
import Testing

@testable import Rifo

struct TabControllerHelperTests {
    private let displays = [
        Display(
            id: 10, number: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            tileArea: CGRect(x: 0, y: 66, width: 1440, height: 834)),
        Display(
            id: 20, number: 2, frame: CGRect(x: 1440, y: 0, width: 1280, height: 800),
            tileArea: CGRect(x: 1440, y: 66, width: 1280, height: 734)),
        Display(
            id: 30, number: 3, frame: CGRect(x: 2720, y: 0, width: 1920, height: 1080),
            tileArea: CGRect(x: 2720, y: 66, width: 1920, height: 1014)),
    ]

    private func window(_ id: WindowID) -> Window {
        Window(id: id, bundleID: "dev.test", app: "Test", title: id, screenNumber: 1)
    }

    @Test func windowIDsSortNumerically() {
        #expect(
            TabController.sortedWindowIDs(["100", "20", "3", "10"]) == ["3", "10", "20", "100"])
        #expect(TabController.sortedWindowIDs(["b", "10", "a", "2"]) == ["2", "10", "a", "b"])
    }

    @Test func floatingFrameCentersAndClampsToArea() {
        let area = displays[1].tileArea
        let centered = TabController.centeredFrame(size: CGSize(width: 800, height: 600), in: area)
        #expect(centered == CGRect(x: 1680, y: 133, width: 800, height: 600))

        let oversized = TabController.centeredFrame(
            size: CGSize(width: 2000, height: 1200), in: area)
        #expect(oversized == area)

        let degenerate = TabController.centeredFrame(
            size: CGSize(width: -20, height: CGFloat.nan), in: area)
        #expect(degenerate.width == 0 && degenerate.height == area.height)
        #expect(area.contains(degenerate))
    }

    @Test func screenCandidateOrderStepsFromFocusedAndIncludesZeroWhenMissing() {
        #expect(
            TabController.screenCandidateOrder(in: displays, focusedDisplay: 20, offset: 1)
                == [30, 10])
        #expect(
            TabController.screenCandidateOrder(in: displays, focusedDisplay: 20, offset: -1)
                == [10, 30])
        #expect(
            TabController.screenCandidateOrder(in: displays, focusedDisplay: nil, offset: 1)
                == [10, 20, 30])
        #expect(
            TabController.screenCandidateOrder(in: displays, focusedDisplay: 999, offset: 1)
                == [10, 20, 30])
        #expect(
            TabController.screenCandidateOrder(in: displays, focusedDisplay: nil, offset: -1)
                == [10, 30, 20])
        #expect(
            TabController.screenCandidateOrder(
                in: [displays[0]], focusedDisplay: nil, offset: 1
            ).isEmpty)
        #expect(
            TabController.screenCandidateOrder(in: displays, focusedDisplay: 10, offset: 0).isEmpty)
    }

    @Test func targetMemberPicksFocusedOrFrontmostInSplit() {
        let splitTab = Tab(members: [window("1"), window("2")], isStacked: false)
        #expect(
            TabController.targetMember(of: splitTab, focused: "2", frontToBack: ["1", "2"]) == "2")
        #expect(
            TabController.targetMember(of: splitTab, focused: "3", frontToBack: ["3", "2", "1"])
                == "2")
        #expect(TabController.targetMember(of: splitTab, focused: nil, frontToBack: []) == "1")
    }
}
