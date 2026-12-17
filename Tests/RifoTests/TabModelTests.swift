// AppKit rather than Foundation, for Date: importing Foundation next to Testing pulls in an
// overlay module that the Command Line Tools ship without its module files.
import AppKit
import Testing

@testable import Rifo

// The rules every action keeps: see TabModel's invariants.
struct TabModelTests {
    private func model(tabs ids: [WindowID]) -> TabModel {
        var model = TabModel()
        model.syncOrder(with: ids, insertingAfter: nil)
        return model
    }

    @Test func splittingMovesThePartnerNextToTheAnchor() {
        var model = model(tabs: ["a", "b", "c"])
        let didSplit = model.split("a", with: "c", isStacked: false)
        #expect(didSplit)
        #expect(model.order.ids == ["a", "c", "b"])
        #expect(model.split(containing: "c")?.ids == ["a", "c"])
    }

    @Test func aWindowIsInOneSplitAtMost() {
        var model = model(tabs: ["a", "b", "c"])
        _ = model.split("a", with: "b", isStacked: false)
        _ = model.split("c", with: "b", isStacked: true)
        #expect(model.splits.count == 1)
        #expect(model.split(containing: "a") == nil)
    }

    @Test func floatingWindowsCannotBeSplit() {
        var model = model(tabs: ["a", "b"])
        model.float("b")
        let didSplit = model.split("a", with: "b", isStacked: false)
        #expect(!didSplit)
        #expect(model.splits.isEmpty)
    }

    @Test func floatingUndoesTheSplitAndTheFill() {
        var model = model(tabs: ["a", "b"])
        _ = model.split("a", with: "b", isStacked: false)
        model.fill("a", returningTo: nil)
        model.float("a")
        #expect(model.splits.isEmpty)
        #expect(!model.isFilled("a"))
    }

    @Test func theSplitKeyTurnsThenUndoes() {
        var model = model(tabs: ["a", "b"])
        _ = model.split("a", with: "b", isStacked: false)
        let results = (0..<3).map { _ in model.pressSplitKey(on: "b", isStacked: true) }
        #expect(results == [.turned, .undone, .notInSplit])
    }

    @Test func aFilledFloatingWindowGoesBackWhereItWas() {
        var model = model(tabs: [])
        let frame = CGRect(x: 100, y: 100, width: 600, height: 400)
        model.adopt("f", floats: true)
        model.fill("f", returningTo: frame)
        let firstReturn = model.unfill("f")
        let secondReturn = model.unfill("f")
        #expect(firstReturn == frame)
        #expect(secondReturn == nil)
    }

    @Test func aFilledTabHasNoFrameToGoBackTo() {
        var model = model(tabs: ["a"])
        model.fill("a", returningTo: CGRect(x: 0, y: 0, width: 10, height: 10))
        let returnFrame = model.unfill("a")
        #expect(returnFrame == nil)
    }

    @Test func theScratchpadFloatsAndCyclesItsWindows() {
        var model = model(tabs: ["a", "b"])
        model.sendToScratchpad("a")
        model.sendToScratchpad("b")
        #expect(model.isFloating("a") && model.isFloating("b"))
        let shown = (0..<3).map { _ in model.takeNextScratchpadWindow() }
        #expect(shown == ["a", "b", "a"])
    }

    @Test func sinkingLeavesTheScratchpadAndRejoinsTheTabs() {
        var model = model(tabs: ["a", "b"])
        model.sendToScratchpad("b")
        model.sink("b", after: "a", on: 1)
        #expect(!model.isFloating("b"))
        #expect(model.scratchpad.isEmpty)
        #expect(model.order.ids == ["a", "b"])
        #expect(model.screen(of: "b") == 1)
    }

    @Test func movingATabCarriesItsSplit() {
        var model = model(tabs: ["a", "b"])
        model.place("a", on: 1)
        _ = model.split("a", with: "b", isStacked: false)
        model.moveTab(of: "b", to: 2)
        #expect(model.screen(of: "a") == 2 && model.screen(of: "b") == 2)
    }

    @Test func forgettingAWindowLeavesNoTraceOfIt() {
        var model = model(tabs: ["a", "b"])
        _ = model.split("a", with: "b", isStacked: false)
        model.place("a", on: 1)
        model.fill("a", returningTo: nil)
        model.forget("a")
        #expect(!model.windowIDs.contains("a"))
        #expect(model.splits.isEmpty)
    }

    @Test func keepOnlyDropsEveryOtherWindow() {
        var model = model(tabs: ["a", "b"])
        model.sendToScratchpad("b")
        model.keepOnly(["a"])
        #expect(model.windowIDs == ["a"])
    }

    @Test func fillingAnAlreadyFilledWindowPreservesOriginalFrame() {
        var model = model(tabs: [])
        let original = CGRect(x: 100, y: 100, width: 600, height: 400)
        let full = CGRect(x: 0, y: 66, width: 1440, height: 834)
        model.adopt("f", floats: true)
        model.fill("f", returningTo: original)
        model.fill("f", returningTo: full)
        #expect(model.unfill("f") == original)
    }
}

struct FocusHistoryTests {
    private let now = Date(timeIntervalSinceReferenceDate: 0)

    @Test func theWindowBeforeIsRemembered() {
        var focus = FocusHistory()
        focus.reported("a", at: now) { _ in true }
        focus.reported("b", at: now) { _ in true }
        #expect(focus.current == "b" && focus.previous == "a")
    }

    @Test func aRequestIsTrustedUntilItsTimeRunsOut() {
        var focus = FocusHistory()
        focus.reported("a", at: now) { _ in true }
        focus.requested("b", trustedUntil: now + 1)
        focus.reported("a", at: now) { _ in true }
        #expect(focus.current == "b")
        focus.reported("a", at: now + 2) { _ in true }
        #expect(focus.current == "a")
    }

    @Test func aClosedRequestIsNotTrusted() {
        var focus = FocusHistory()
        focus.requested("b", trustedUntil: now + 1)
        focus.reported("a", at: now) { $0 != "b" }
        #expect(focus.current == "a")
    }

    @Test func aClosedWindowCannotBeGoneBackTo() {
        var focus = FocusHistory()
        focus.reported("a", at: now) { _ in true }
        focus.reported("b", at: now) { _ in true }
        focus.forget("a")
        #expect(focus.previous == nil)
    }

    @Test func forgettingLastPreservesPreviousWhenSettlingElsewhere() {
        var focus = FocusHistory()
        focus.reported("a", at: now) { _ in true }
        focus.reported("b", at: now) { _ in true }
        focus.forget("b")
        #expect(focus.last == nil && focus.previous == "a")
        focus.reported("c", at: now) { _ in true }
        #expect(focus.last == "c" && focus.previous == "a")
    }
}
