// AppKit rather than Foundation, for Date: see ModelStoreTests.
import AppKit
import Testing

@testable import Rifo

// A 1440 × 834 tab area below a 30 pt menu bar and the 36 pt tab bar.
private let area = CGRect(x: 0, y: 66, width: 1440, height: 834)

// Two windows, which every valid split has.
private func makeSplit(_ ids: [WindowID] = ["a", "b"], stacked: Bool = false) throws -> Split {
    try #require(Split(ids: ids, isStacked: stacked))
}

struct SplitTests {
    @Test func sideBySideHalvesShareTheWidth() throws {
        let split = try makeSplit()
        #expect(split.frame(of: "a", in: area) == CGRect(x: 0, y: 66, width: 720, height: 834))
        #expect(split.frame(of: "b", in: area) == CGRect(x: 720, y: 66, width: 720, height: 834))
    }

    @Test func stackedPutsTheFirstOnTop() throws {
        let split = try makeSplit(stacked: true)
        #expect(split.frame(of: "a", in: area) == CGRect(x: 0, y: 66, width: 1440, height: 417))
        #expect(split.frame(of: "b", in: area) == CGRect(x: 0, y: 483, width: 1440, height: 417))
    }

    @Test func growingEitherHalfMovesTheDividerTowardTheOther() throws {
        var split = try makeSplit()
        split.resize("a", by: 144, in: area)
        #expect(split.frame(of: "a", in: area)?.width == 864)
        split.resize("b", by: 288, in: area)
        #expect(split.frame(of: "a", in: area)?.width == 576)
    }

    @Test func neitherHalfDisappears() throws {
        var split = try makeSplit()
        split.resize("a", by: 10_000, in: area)
        #expect(split.ratio == 1 - Split.minRatio)
        split.resize("a", by: -10_000, in: area)
        #expect(split.ratio == Split.minRatio)
    }

    @Test func aWindowOutsideTheSplitHasNoFrame() throws {
        #expect(try makeSplit().frame(of: "c", in: area) == nil)
    }

    @Test func swappingKeepsEachWindowsSize() throws {
        var split = try makeSplit()
        split.resize("a", by: 144, in: area)
        split.swapHalves()
        #expect(split.ids == ["b", "a"])
        #expect(split.frame(of: "a", in: area)?.width == 864)
    }

    @Test func onlyTwoDifferentWindowsMakeASplit() {
        #expect(Split(ids: ["a"], isStacked: false) == nil)
        #expect(Split(ids: ["a", "a"], isStacked: false) == nil)
        #expect(Split(ids: ["a", "b", "c"], isStacked: false) == nil)
        #expect(Split(ids: ["a", "b"], isStacked: false, ratio: 0.99) == nil)
        #expect(Split(ids: ["a", "b"], isStacked: false, ratio: .nan) == nil)
    }

    @Test func swappingAtMinRatioClampsAndSurvivesCodable() throws {
        var split = try makeSplit()
        split.resize("a", by: 10_000, in: area)
        split.swapHalves()
        #expect(split.ids == ["b", "a"])
        #expect(split.ratio == Split.minRatio)
        let data = try JSONEncoder().encode(split)
        #expect(try JSONDecoder().decode(Split.self, from: data) == split)
    }
}

struct PlacementTests {
    private let target = area
    // A terminal's frame after rounding its height to whole lines.
    private let rounded = CGRect(x: 0, y: 66, width: 1440, height: 820)
    private var placement = Placement()
    private var now = Date(timeIntervalSinceReferenceDate: 0)

    // One look at the window, `later` seconds after the one before.
    private mutating func moves(
        to target: CGRect, from actual: CGRect, later: TimeInterval = Placement.settleTime
    ) -> Bool {
        now += later
        return placement.needsMove("a", to: target, from: actual, at: now)
    }

    // Asked, asked again, then given up on.
    private mutating func refuse() {
        _ = moves(to: target, from: rounded)
        _ = moves(to: target, from: rounded)
        _ = moves(to: target, from: rounded)
    }

    @Test mutating func aWindowAlreadyInPlaceStays() {
        #expect(!moves(to: target, from: target.offsetBy(dx: 1, dy: 0)))
    }

    @Test mutating func aWindowElsewhereMoves() {
        #expect(moves(to: target, from: CGRect(x: 0, y: 30, width: 800, height: 600)))
    }

    @Test mutating func aSlowAppIsNotTakenToRefuse() {
        #expect(moves(to: target, from: rounded))
        let soon = moves(to: target, from: rounded, later: 0.01)
        let stillSoon = moves(to: target, from: rounded, later: 0.01)
        #expect(!soon && !stillSoon)
        #expect(moves(to: target, from: rounded))
    }

    // Asking again would resize the terminal forever.
    @Test mutating func aWindowRefusingTheSizeIsAskedTwiceAndNoMore() {
        let asked = (0..<5).map { _ in moves(to: target, from: rounded) }
        #expect(asked == [true, true, false, false, false])
    }

    @Test mutating func aRefusingWindowDraggedAwayIsStillPutBack() {
        refuse()
        #expect(moves(to: target, from: rounded.offsetBy(dx: 300, dy: 200)))
    }

    @Test mutating func aNewTargetIsAlwaysTried() {
        refuse()
        #expect(moves(to: CGRect(x: 0, y: 66, width: 720, height: 834), from: rounded))
    }
}

struct TabGroupTests {
    private func windows(_ ids: [WindowID]) -> [Window] {
        ids.map { Window(id: $0, bundleID: "", app: $0, title: $0, screenNumber: 1) }
    }

    @Test func eachWindowIsATab() {
        let tabs = Tab.group(windows(["a", "b", "c"]), splits: [])
        #expect(tabs.map(\.ids) == [["a"], ["b"], ["c"]])
    }

    @Test func aSplitIsOneTabInItsOwnOrder() throws {
        let splits = [try makeSplit(["c", "a"], stacked: true)]
        let tabs = Tab.group(windows(["a", "b", "c"]), splits: splits)
        #expect(tabs.map(\.ids) == [["c", "a"], ["b"]])
        #expect(tabs.first?.isStacked == true)
    }

    @Test func aSplitMissingAHalfShowsTheOtherAlone() throws {
        let splits = [try makeSplit(["a", "x"])]
        #expect(Tab.group(windows(["a", "b"]), splits: splits).map(\.ids) == [["a"], ["b"]])
    }
}

struct DisplayTests {
    private let left = Display(
        id: 1, number: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), tileArea: area)
    private let right = Display(
        id: 2, number: 2, frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080),
        tileArea: CGRect(x: 1440, y: 66, width: 1920, height: 1014))

    @Test func aWindowBelongsToTheScreenUnderItsCentre() {
        let window = CGRect(x: 1300, y: 100, width: 800, height: 600)
        #expect(Display.containing(window, in: [left, right]) == right)
    }

    @Test func aWindowOffEveryScreenBelongsToTheNearest() {
        let window = CGRect(x: -900, y: 100, width: 800, height: 600)
        #expect(Display.containing(window, in: [left, right]) == left)
    }

    @Test func screensStepLeftToRight() {
        #expect(Display.ordered([right, left]) == [left, right])
    }

    @Test func aFloatingWindowIsCentredInTheTabArea() {
        let frame = left.centered(scale: 0.5)
        #expect(frame.midX == area.midX && frame.midY == area.midY)
        // 834 × 0.25 = 208.5 is rounded to 209 on each side.
        #expect(frame.width == 720 && frame.height == 417)
    }
}
