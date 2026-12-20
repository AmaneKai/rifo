// AppKit rather than Foundation: see ModelStoreTests.
import AppKit
import Testing

@testable import Rifo

private let area = CGRect(x: 0, y: 66, width: 1440, height: 834)

struct SplitOrderTests {
    private func model() -> TabModel {
        var model = TabModel()
        model.syncOrder(with: ["a", "b"], insertingAfter: nil)
        _ = model.split("a", with: "b", isStacked: false)
        return model
    }

    @Test func aNewWindowGoesAfterASplitNotInsideIt() {
        var model = model()
        model.syncOrder(with: ["a", "b", "c"], insertingAfter: "a")
        #expect(model.order.ids == ["a", "b", "c"])
    }

    @Test func swappingHalvesSwapsTheirOrder() {
        var model = model()
        model.swapSplitHalves(containing: "a")
        #expect(model.order.ids == ["b", "a"])
    }

    @Test func focusingAHalfEndsTheOthersZoom() {
        var model = model()
        model.fill("a", returningTo: nil)
        model.unfillSiblings(of: "b")
        #expect(!model.isFilled("a"))
    }

    @Test func aStateWithABrokenInvariantIsRefused() throws {
        let data = try JSONEncoder().encode(model())
        let text = try #require(String(data: data, encoding: .utf8))
        let damaged = text.replacingOccurrences(of: #""floating":[]"#, with: #""floating":["a"]"#)
        #expect(damaged != text)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(TabModel.self, from: Data(damaged.utf8))
        }
    }
}

struct FailedFocusTests {
    private let now = Date(timeIntervalSinceReferenceDate: 0)

    @Test(arguments: [true, false]) func theWindowBeforeSurvives(targetExists: Bool) {
        var focus = FocusHistory()
        focus.reported("p", at: now) { _ in true }
        focus.reported("a", at: now) { _ in true }
        focus.requested("b", trustedUntil: now + 1)
        focus.reported("a", at: now + 2) { $0 != "b" || targetExists }
        #expect(focus.current == "a" && focus.previous == "p")
    }
}

struct ForgottenFocusTests {
    private let now = Date(timeIntervalSinceReferenceDate: 0)

    private func history() -> FocusHistory {
        var focus = FocusHistory()
        focus.reported("p", at: now) { _ in true }
        focus.reported("a", at: now) { _ in true }
        focus.requested("b", trustedUntil: now + 1)
        return focus
    }

    @Test func closingTheRequestedWindowKeepsTheOneBefore() {
        var focus = history()
        focus.forget("b")
        focus.reported("a", at: now) { _ in true }
        #expect(focus.current == "a" && focus.previous == "p")
    }

    @Test func aClosedWindowIsNotBroughtBackByARollback() {
        var focus = history()
        focus.forget("p")
        focus.reported("a", at: now + 2) { _ in true }
        #expect(focus.previous == nil)
    }
}

struct RestoreWaitTests {
    private let deadline = Date(timeIntervalSinceReferenceDate: 10)

    @Test func windowsOnOtherSpacesStayRemembered() {
        var wait = RestoreWait()
        wait.begin(remembering: ["here", "gone"], until: deadline)
        #expect(wait.giveUp(at: deadline - 1) { [] } == [])
        #expect(wait.giveUp(at: deadline) { nil } == [])
        #expect(wait.giveUp(at: deadline) { ["here"] } == ["gone"])
        #expect(wait.awaits("here", isFound: false))
        wait.found("here")
        #expect(!wait.isWaiting)
    }
}

@MainActor
struct DragTests {
    @Test func aWindowHeldByTheMouseIsNotJudged() {
        let controller = TabController()
        controller.isMouseDown = { true }
        controller.onScreen = [OnScreenWindow(id: "a", frame: area)]
        controller.applyLayout()
        #expect(!controller.placement.hasPendingAttempt)
        #expect(controller.recheckPending)
    }
}

@MainActor
struct SplitResizeTests {
    private func splitController(showing: [String]) -> TabController {
        let controller = TabController()
        let element = AXUIElementCreateApplication(getpid())
        for id in ["a", "b"] {
            controller.windows.add(
                AXWindow(element: element, id: id, pid: getpid()),
                bundleID: "dev.test", app: "Test", title: id)
        }
        controller.displays = [Display(id: 1, number: 1, frame: area, tileArea: area)]
        controller.model.syncOrder(with: ["a", "b"], insertingAfter: nil)
        _ = controller.model.split("a", with: "b", isStacked: false)
        controller.model.place("a", on: 1)
        controller.model.place("b", on: 1)
        controller.onScreen = showing.map { OnScreenWindow(id: $0, frame: area) }
        controller.focus.requested("a", trustedUntil: .distantFuture)
        return controller
    }

    @Test func aSplitWithAHalfOutOfSightIsNotResized() {
        let controller = splitController(showing: ["a"])
        #expect(!controller.resizeFocused(.resizeWider))
        #expect(controller.model.split(containing: "a")?.ratio == Split.evenRatio)
    }

    @Test func aKeyThatCannotMoveTheDividerDoesNothing() {
        let controller = splitController(showing: ["a", "b"])
        #expect(!controller.resizeFocused(.resizeTaller))
        #expect(controller.resizeFocused(.resizeWider))
    }
}

struct ScratchpadFillTests {
    @Test func aFilledWindowsOldFrameIsHandedBack() {
        var model = TabModel()
        model.float("a")
        model.fill("a", returningTo: area)
        #expect(model.sendToScratchpad("a") == area)
        #expect(!model.isFilled("a"))
    }
}

struct UntrustedInputTests {
    @Test func shiftAloneIsNotAModifierForAGlobalKey() {
        let result = SettingsFile.parse("bind shift-h next")
        #expect(result.problems.count == 1)
    }

    @Test func aConfigOthersCanWriteIsNotUsed() throws {
        let path = NSTemporaryDirectory() + "rifo-config-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: path) }
        try "terminal /tmp/evil".write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o666], ofItemAtPath: path)
        let result = SettingsFile(path: path).load()
        #expect(result.isRejected)
        #expect(result.settings.terminal == Settings().terminal)
    }

    @Test func aCommandCrossesTheSocketAndIsAnswered() async throws {
        let directory = "/tmp/rifo-\(UUID().uuidString.prefix(8))"
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let path = directory + "/s"
        let source = try #require(CommandSocket.listen(at: path) { _ in .notReady })
        defer { source.cancel() }
        let reply = await Task.detached { CommandSocket.send(.next, to: path) }.value
        #expect(reply == CommandSocket.Reply.notReady.rawValue)
        let mode = try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions]
        #expect(mode as? Int == 0o600)
    }

    @Test(arguments: 0..<20) func aStartedProgramReportsItsExitStatus(_: Int) async throws {
        let status = await withCheckedContinuation { continuation in
            do {
                try Spawn.run(["sh", "-c", "exit 3"]) { continuation.resume(returning: $0) }
            } catch {
                continuation.resume(returning: -1)
            }
        }
        #expect(status == 3)
    }

    @Test func whatIsStartedFindsProgramsOutsideLaunchdsPath() {
        #expect(Spawn.environment()["PATH"]?.contains("/opt/homebrew/bin") == true)
    }
}
