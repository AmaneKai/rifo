import AppKit
import Testing

@testable import Rifo

// One test per bug that reached the controller.
@MainActor
struct TabControllerTests {
    private let left = Display(
        id: 10, number: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        tileArea: CGRect(x: 0, y: 66, width: 1440, height: 834))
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

    @Test func switchingAsksMacOSOnlyWhenTheKnownFocusCannotBeRight() {
        let controller = TabController()
        register("a", in: controller)
        let now = Date()
        #expect(controller.needsFocusReport(frontmost: getpid(), at: now))

        controller.focus.reported("a", at: now, exists: { _ in true })
        #expect(!controller.needsFocusReport(frontmost: getpid(), at: now))
        #expect(controller.needsFocusReport(frontmost: getpid() + 1, at: now))

        // On its way to the front, so the app still in front proves nothing.
        controller.focus.requested("a", trustedUntil: now + 1)
        #expect(!controller.needsFocusReport(frontmost: getpid() + 1, at: now))
        #expect(controller.needsFocusReport(frontmost: getpid() + 1, at: now + 2))
    }

    @Test func onlyAWindowCoveringTheBarCanBeFullScreen() {
        let controller = TabController()
        controller.displays = [left, right]
        #expect(controller.fillsTileArea(left.tileArea))
        #expect(controller.fillsTileArea(right.tileArea))
        #expect(!controller.fillsTileArea(left.frame))
    }

    @Test func onlyFocusCommandsSkipTheFirstRefresh() {
        let quick = Command.allCases.filter(\.onlyMovesFocus)
        #expect(quick.count == 14)
        #expect(!quick.contains { $0.movesWindow || $0 == .close || $0 == .refresh })
    }

    @Test func aWindowThatLeavesTheScreenMidMoveStopsTheRechecks() {
        let controller = TabController()
        // Not the real mouse, which may well be held down while the tests run.
        controller.isMouseDown = { false }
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

    @Test func theLastWindowClosingEmptiesTheBarWithoutAskingAnyApp() {
        // A screen number no real bar has, so nothing is drawn.
        let screen = Display(id: 30, number: 99, frame: left.frame, tileArea: left.tileArea)
        let controller = TabController()
        register("a", in: controller)
        controller.displays = [screen]
        controller.onScreen = [OnScreenWindow(id: "a", frame: left.tileArea)]
        controller.model.syncOrder(with: ["a"], insertingAfter: nil)
        controller.model.place("a", on: screen.id)
        var asked = false
        controller.focusedElement = {
            asked = true
            return nil
        }
        controller.render()
        #expect(controller.strip.latest.count == 1)

        controller.handle(.gone("a"))

        #expect(controller.strip.latest.isEmpty)
        #expect(!asked)
    }
}
