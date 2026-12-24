// AppKit rather than Foundation: see ModelStoreTests.
import AppKit
import Testing

@testable import Rifo

// Apps that do not answer in time must not leave rifo with a wrong belief.
@MainActor
struct BusyAppTests {
    private static let checkInterval = Duration.milliseconds(50)
    private static let maxChecks = 60

    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)

    // Its state goes to a folder of its own, as these tests refresh, which saves.
    private func makeController() -> TabController {
        let controller = TabController()
        let path = folder.appendingPathComponent("state.json").path
        controller.store = ModelStore(path: path, session: "test")
        controller.focusedElement = { nil }
        return controller
    }

    // This process's own element and no real pid, so no app is moved or brought forward.
    private func window(_ id: WindowID) -> AXWindow {
        AXWindow(element: AXUIElementCreateApplication(getpid()), id: id, pid: -1)
    }

    private func controllerWithUnansweredWindow() -> TabController {
        let controller = makeController()
        controller.isResizable = { _ in nil }
        controller.handle(.appeared(window("a"), .current))
        return controller
    }

    @Test func aWindowIsNotFloatedBecauseItsAppDidNotAnswer() {
        let controller = controllerWithUnansweredWindow()
        #expect(!controller.model.isFloating("a"))
        #expect(controller.undecidedSizes["a"] != nil)

        controller.isResizable = { _ in true }
        controller.decideSizes(at: Date())
        #expect(!controller.model.isFloating("a"))
        #expect(controller.undecidedSizes.isEmpty)
    }

    @Test func aFixedSizeWindowFloatsOnceItsAppAnswers() {
        let controller = controllerWithUnansweredWindow()
        controller.decideSizes(at: Date())
        #expect(controller.undecidedSizes["a"] != nil)
        #expect(controller.recheckPending)

        controller.isResizable = { _ in false }
        controller.decideSizes(at: Date())
        #expect(controller.model.isFloating("a"))
        #expect(controller.undecidedSizes.isEmpty)
    }

    @Test func anAppThatNeverAnswersIsNotAskedForEver() {
        let controller = controllerWithUnansweredWindow()
        controller.decideSizes(at: .distantFuture)
        #expect(!controller.model.isFloating("a"))
        #expect(controller.undecidedSizes.isEmpty)
        #expect(!controller.recheckPending)
    }

    @Test func anAppThatCannotBeReachedGivesNoAnswer() {
        let noSuchProcess: pid_t = 99_999_999
        let element = AXUIElementCreateApplication(noSuchProcess)
        let window = AXWindow(element: element, id: "a", pid: noSuchProcess)
        // Without Accessibility permission, as in CI, macOS refuses before looking for the app.
        guard AXIsProcessTrusted() else { return }
        #expect(window.isResizable == nil)
    }

    @Test func onlyAnswersSlowEnoughToFeelAreReported() {
        let quick = AX.slowAnswerTime / 2
        #expect(AX.slowReport("AXTitle", took: quick, .success) == nil)
        #expect(
            AX.slowReport("AXTitle", took: 0.12, .success) == "was slow to answer: AXTitle, 120 ms")
        #expect(
            AX.slowReport("AXTitle", took: 0.5, .cannotComplete)
                == "did not answer: AXTitle, 500 ms")
    }

    @Test func aFocusMacOSNeverConfirmsIsGivenUp() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let controller = makeController()
        controller.windows.add(window("a"), bundleID: "dev.test", app: "Test", title: "a")
        controller.focusWindow("a")
        #expect(controller.focus.current == "a")

        for _ in 0..<Self.maxChecks where controller.focus.current != nil {
            try await Task.sleep(for: Self.checkInterval)
        }
        #expect(controller.focus.current == nil)
    }
}
