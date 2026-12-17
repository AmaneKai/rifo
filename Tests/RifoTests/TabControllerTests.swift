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
}
