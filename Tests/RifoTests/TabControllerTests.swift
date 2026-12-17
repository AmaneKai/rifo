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

@MainActor
struct TabControllerBehaviourTests {
    private let left = Display(
        id: 10, number: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        tileArea: CGRect(x: 0, y: 66, width: 1440, height: 834))
    private let middle = Display(
        id: 15, number: 2, frame: CGRect(x: 1440, y: 0, width: 1280, height: 800),
        tileArea: CGRect(x: 1440, y: 66, width: 1280, height: 734))
    private let right = Display(
        id: 20, number: 2, frame: CGRect(x: 1440, y: 0, width: 1280, height: 800),
        tileArea: CGRect(x: 1440, y: 66, width: 1280, height: 734))

    private func register(_ id: WindowID, in controller: TabController) {
        // This process's own element: moving it does nothing to any real window.
        let element = AXUIElementCreateApplication(getpid())
        controller.windows.add(
            AXWindow(element: element, id: id, pid: getpid()),
            bundleID: "dev.test", app: "Test", title: id)
    }

    @Test func aFilledFloatingWindowMovedToAnotherScreenReturnsThere() {
        let original = CGRect(x: 100, y: 100, width: 600, height: 400)
        let controller = TabController()
        register("f", in: controller)
        controller.displays = [left, right]
        controller.onScreen = [OnScreenWindow(id: "f", frame: left.tileArea)]
        controller.model.adopt("f", floats: true)
        controller.model.fill("f", returningTo: original)
        controller.focus.requested("f", trustedUntil: .distantFuture)

        controller.moveFocusedToScreen(by: 1)

        let returnFrame = controller.model.unfill("f")
        #expect(returnFrame.map(right.tileArea.contains) == true)
    }

    @Test func aFailedSaveIsTriedAgain() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        // A file where the state's folder should be makes the first save fail.
        try Data().write(to: root)
        let path = root.appendingPathComponent("state.json").path
        let controller = TabController()
        controller.store = ModelStore(path: path, session: "test")
        controller.model.adopt("f", floats: true)
        controller.saveModel()

        try FileManager.default.removeItem(at: root)
        controller.saveModel()

        #expect(controller.store.load() == controller.model)
    }

    @Test func splitToggleFillAndFloatCycleTracksFocusAndPlacement() throws {
        let controller = TabController()
        controller.displays = [left]
        controller.focusedDisplay = left.id
        register("a", in: controller)
        register("b", in: controller)
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: left.tileArea),
            OnScreenWindow(id: "b", frame: left.tileArea),
        ]
        controller.model.syncOrder(with: ["a", "b"], insertingAfter: nil)
        controller.model.place("a", on: left.id)
        controller.model.place("b", on: left.id)
        let splitAB = controller.model.split("a", with: "b", isStacked: false)
        #expect(splitAB)
        controller.focus.requested("b", trustedUntil: .distantFuture)
        controller.focus.requested("a", trustedUntil: .distantFuture)

        controller.applyLayout()
        #expect(controller.placement.hasPendingAttempt)

        controller.toggleFill()
        #expect(controller.model.isFilled("a"))
        let split = try #require(controller.model.split(containing: "a"))
        let rightHalf = try #require(split.frame(of: "b", in: left.tileArea))
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: left.tileArea),
            OnScreenWindow(id: "b", frame: rightHalf),
        ]
        controller.applyLayout()
        #expect(!controller.placement.hasPendingAttempt)

        controller.toggleFill()
        #expect(!controller.model.isFilled("a"))
        #expect(controller.model.split(containing: "a")?.ids == ["a", "b"])
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: left.tileArea),
            OnScreenWindow(id: "b", frame: rightHalf),
        ]
        controller.applyLayout()
        #expect(controller.placement.hasPendingAttempt)

        controller.toggleFloat()
        #expect(controller.model.isFloating("a"))
        #expect(controller.model.splits.isEmpty)
        #expect(controller.model.order.ids == ["b"])
        #expect(!controller.placement.hasPendingAttempt)

        let floated = controller.centeredFloatingFrame(on: left)
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: floated),
            OnScreenWindow(id: "b", frame: left.tileArea),
        ]
        controller.toggleFloat()
        #expect(!controller.model.isFloating("a"))
        #expect(controller.model.order.ids == ["b", "a"])
        #expect(controller.model.screen(of: "a") == left.id)
        controller.applyLayout()
        #expect(controller.placement.hasPendingAttempt)
    }

    @Test func filledFloatingMoveToScreenStaysOnTargetDuringWindowServerLag() {
        let original = CGRect(x: 100, y: 100, width: 600, height: 400)
        let controller = TabController()
        register("f", in: controller)
        controller.displays = [left, right]
        controller.focusedDisplay = left.id
        controller.onScreen = [OnScreenWindow(id: "f", frame: left.tileArea)]
        controller.model.adopt("f", floats: true)
        controller.model.fill("f", returningTo: original)
        controller.focus.requested("f", trustedUntil: .distantFuture)

        controller.moveFocusedToScreen(by: 1)
        #expect(controller.focusedDisplay == right.id)
        #expect(controller.displayOf("f")?.id == right.id)

        controller.applyLayout()
        #expect(controller.placement.hasPendingAttempt)
        #expect(controller.recheckPending)
        #expect(controller.displayOf("f")?.id == right.id)
        #expect(controller.model.framesBeforeFill["f"].map(right.tileArea.contains) == true)

        controller.toggleFill()
        #expect(!controller.model.isFilled("f"))
        #expect(controller.model.framesBeforeFill["f"] == nil)
        #expect(!controller.placement.hasPendingAttempt)
    }

    @Test func scratchpadFilledWindowMovesToFocusedScreenAndUnfillsThere() {
        let controller = TabController()
        register("s", in: controller)
        controller.displays = [left, right]
        controller.focusedDisplay = left.id
        controller.onScreen = [
            OnScreenWindow(id: "s", frame: CGRect(x: 100, y: 100, width: 600, height: 400))
        ]
        controller.focus.requested("s", trustedUntil: .distantFuture)

        controller.moveToScratchpad()
        #expect(controller.model.scratchpad == ["s"])
        controller.onScreen = []
        controller.pendingMinimize["s"] = nil

        controller.toggleScratchpad()
        let leftFloat = controller.centeredFloatingFrame(on: left)
        controller.onScreen = [OnScreenWindow(id: "s", frame: leftFloat)]
        controller.toggleFill()
        #expect(controller.model.isFilled("s"))
        #expect(controller.model.framesBeforeFill["s"] == leftFloat)

        controller.toggleScratchpad()
        controller.onScreen = []
        controller.pendingMinimize["s"] = nil

        controller.focusedDisplay = right.id
        controller.toggleScratchpad()
        #expect(controller.model.isFilled("s"))
        #expect(controller.model.framesBeforeFill["s"].map(right.tileArea.contains) == true)
        #expect(controller.displayOf("s")?.id == right.id)

        controller.onScreen = [OnScreenWindow(id: "s", frame: left.tileArea)]
        controller.applyLayout()
        #expect(controller.placement.hasPendingAttempt)
        #expect(controller.recheckPending)

        controller.toggleFill()
        #expect(!controller.model.isFilled("s"))
        #expect(controller.model.framesBeforeFill["s"] == nil)
    }

    @Test func assignScreensKeepsSplitHalvesTogetherOnScreenDisconnect() {
        let controller = TabController()
        register("a", in: controller)
        register("b", in: controller)
        controller.displays = [left, right]
        controller.model.syncOrder(with: ["a", "b"], insertingAfter: nil)
        controller.model.place("a", on: right.id)
        controller.model.place("b", on: right.id)
        let splitAB = controller.model.split("a", with: "b", isStacked: false)
        #expect(splitAB)
        controller.displays = [left]
        controller.onScreen = [OnScreenWindow(id: "a", frame: left.tileArea)]
        controller.assignScreens()
        #expect(controller.model.screen(of: "a") == left.id)
        #expect(controller.model.screen(of: "b") == left.id)

        let farRight = Display(
            id: 30, number: 3, frame: CGRect(x: 2720, y: 0, width: 1920, height: 1080),
            tileArea: CGRect(x: 2720, y: 66, width: 1920, height: 1014))
        controller.displays = [left, middle]
        controller.model.place("a", on: farRight.id)
        controller.model.place("b", on: farRight.id)
        controller.focus.requested("a", trustedUntil: .distantFuture)
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: left.tileArea),
            OnScreenWindow(id: "b", frame: middle.tileArea),
        ]
        controller.assignScreens()
        #expect(controller.model.screen(of: "a") == left.id)
        #expect(controller.model.screen(of: "b") == left.id)
    }

    @Test func moveKeepsMinimizedSplitPartnerTogetherAndStepCrossesFromFloatingWindow() {
        let controller = TabController()
        for id in ["a", "b", "c", "d", "f"] { register(id, in: controller) }
        controller.displays = [left, right]
        controller.focusedDisplay = left.id
        controller.model.syncOrder(with: ["a", "b", "c", "d"], insertingAfter: nil)
        for id in ["a", "b", "c", "d"] { controller.model.place(id, on: left.id) }
        let splitAB = controller.model.split("a", with: "b", isStacked: false)
        let splitCD = controller.model.split("c", with: "d", isStacked: false)
        #expect(splitAB)
        #expect(splitCD)
        controller.model.adopt("f", floats: true)

        controller.onScreen = [
            OnScreenWindow(id: "a", frame: left.tileArea),
            OnScreenWindow(id: "c", frame: left.tileArea),
            OnScreenWindow(id: "f", frame: right.tileArea),
        ]
        controller.focus.requested("a", trustedUntil: .distantFuture)

        controller.step(.moveNext)
        #expect(controller.model.order.ids == ["c", "d", "a", "b"])
        controller.step(.movePrev)
        #expect(controller.model.order.ids == ["a", "b", "c", "d"])

        controller.focusedDisplay = right.id
        controller.focus.requested("f", trustedUntil: .distantFuture)
        #expect(controller.visibleTabs().isEmpty)

        controller.step(.movePrev)
        #expect(controller.focused == "f")
        controller.step(.prev)
        #expect(controller.focused == "c")
    }

    @Test func applyLayoutKeepsRecheckNeededWhileSecondWindowIsMidSettle() {
        let controller = TabController()
        register("a", in: controller)
        register("b", in: controller)
        controller.displays = [left, right]
        controller.model.syncOrder(with: ["a", "b"], insertingAfter: nil)
        controller.model.place("a", on: left.id)
        controller.model.place("b", on: right.id)

        let wrongLeft = CGRect(x: 20, y: 80, width: 500, height: 500)
        let wrongRight = CGRect(x: 1500, y: 80, width: 500, height: 500)
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: wrongLeft),
            OnScreenWindow(id: "b", frame: wrongRight),
        ]
        controller.applyLayout()
        #expect(controller.placement.hasPendingAttempt)
        #expect(controller.recheckPending)

        controller.recheckPending = false
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: left.tileArea),
            OnScreenWindow(id: "b", frame: wrongRight),
        ]
        controller.applyLayout()
        #expect(controller.placement.hasPendingAttempt)
        #expect(controller.recheckPending)

        controller.recheckPending = false
        controller.onScreen = [
            OnScreenWindow(id: "a", frame: left.tileArea),
            OnScreenWindow(id: "b", frame: right.tileArea),
        ]
        controller.applyLayout()
        #expect(!controller.placement.hasPendingAttempt)
        #expect(!controller.recheckPending)
    }

    @Test func closingTrustsRifosFocusOverAMacOSThatLagsBehind() {
        let controller = TabController()
        register("a", in: controller)
        var asked = false
        controller.focusedElement = {
            asked = true
            return nil
        }
        controller.focus.requested("a", trustedUntil: .distantFuture)

        controller.closeFocused()

        #expect(!asked)
    }

    @Test func aWindowThatLeavesTheScreenMidMoveStopsTheRechecks() {
        let controller = TabController()
        register("a", in: controller)
        controller.displays = [left, right]
        controller.model.syncOrder(with: ["a"], insertingAfter: nil)
        controller.model.place("a", on: left.id)
        let wrong = CGRect(x: 20, y: 80, width: 500, height: 500)
        controller.onScreen = [OnScreenWindow(id: "a", frame: wrong)]
        controller.applyLayout()

        controller.recheckPending = false
        controller.onScreen = []
        controller.applyLayout()

        #expect(!controller.placement.hasPendingAttempt)
        #expect(!controller.recheckPending)
    }

    @Test func restoreWaitPreservesSplitsAndOrderUntilRestoreGraceExpires() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ModelStore(
            path: root.appendingPathComponent("state.json").path, session: "test")
        var saved = TabModel()
        saved.syncOrder(with: ["1", "2", "3"], insertingAfter: nil)
        saved.place("1", on: left.id)
        saved.place("2", on: left.id)
        saved.place("3", on: left.id)
        let splitSaved = saved.split("1", with: "2", isStacked: false)
        #expect(splitSaved)
        try store.save(saved)

        let controller = TabController()
        controller.store = store
        controller.restoreModel()
        register("1", in: controller)

        let before = Date() + 1
        let endedBefore = controller.restore.endIfDue(at: before)
        #expect(!endedBefore)
        reconcileModel(in: controller, at: before)
        #expect(controller.model.splits.map(\.ids) == [["1", "2"]])
        #expect(controller.model.order.ids == ["1", "2", "3"])

        register("2", in: controller)
        let after = Date() + Config.restoreGrace + 1
        let endedAfter = controller.restore.endIfDue(at: after)
        #expect(endedAfter)
        controller.model.keepOnly(Set(controller.windows.ids))
        reconcileModel(in: controller, at: after)
        #expect(controller.model.splits.map(\.ids) == [["1", "2"]])
        #expect(controller.model.order.ids == ["1", "2"])
        #expect(!controller.model.windowIDs.contains("3"))
    }

    private func reconcileModel(in controller: TabController, at now: Date) {
        let splittable = controller.model.windowIDs.filter {
            controller.isTabbed($0) || controller.isAwaited($0, at: now)
        }
        controller.model.undoSplits(keeping: splittable)
        let awaitedOrder = controller.model.order.ids.filter { controller.isAwaited($0, at: now) }
        let tabbed = TabController.sortedWindowIDs(
            controller.windows.ids.filter(controller.isTabbed))
        controller.model.syncOrder(with: tabbed + awaitedOrder, insertingAfter: nil)
    }
}
