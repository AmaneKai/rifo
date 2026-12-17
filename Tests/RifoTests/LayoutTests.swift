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

    @Test func swappingAtMinRatioClampsAndSurvivesCodable() throws {
        var split = try makeSplit()
        split.resize("a", by: 10_000, in: area)
        split.swapHalves()
        #expect(split.ids == ["b", "a"])
        #expect(split.ratio == Split.minRatio)
        let data = try JSONEncoder().encode(split)
        #expect(try JSONDecoder().decode(Split.self, from: data) == split)
    }

    @Test func onlyTwoDifferentWindowsMakeASplit() {
        #expect(Split(ids: ["a"], isStacked: false) == nil)
        #expect(Split(ids: ["a", "a"], isStacked: false) == nil)
        #expect(Split(ids: ["a", "b", "c"], isStacked: false) == nil)
        #expect(Split(ids: ["a", "b"], isStacked: false, ratio: 0.99) == nil)
        #expect(Split(ids: ["a", "b"], isStacked: false, ratio: 0.05) == nil)
        #expect(Split(ids: ["a", "b"], isStacked: false, ratio: .nan) == nil)
        #expect(Split(ids: ["a", "b"], isStacked: false, ratio: .infinity) == nil)
    }

    @Test func containsAndResizeEdgeCases() throws {
        var split = try makeSplit()
        #expect(split.contains("a") && split.contains("b") && !split.contains("c"))
        let before = split.ratio
        split.resize("c", by: 100, in: area)
        split.resize("a", by: .nan, in: area)
        split.resize("a", by: .infinity, in: area)
        split.resize("a", by: 100, in: .zero)
        #expect(split.ratio == before)
    }

    @Test func invalidEncodedSplitIsRejected() throws {
        let cases = [
            #"{"ids":["a"],"isStacked":false,"ratio":0.5}"#,
            #"{"ids":["a","a"],"isStacked":false,"ratio":0.5}"#,
            #"{"ids":["a","b"],"isStacked":false,"ratio":0.09}"#,
            #"{"ids":["a","b"],"isStacked":false,"ratio":0.91}"#,
        ]
        for json in cases {
            #expect(throws: (any Error).self) {
                try JSONDecoder().decode(Split.self, from: Data(json.utf8))
            }
        }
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

    @Test mutating func forgettingResetsRefusal() {
        refuse()
        #expect(!moves(to: target, from: rounded))
        placement.forget("a")
        #expect(moves(to: target, from: rounded))
    }

    @Test mutating func matchingTargetResetsAttemptCount() {
        #expect(moves(to: target, from: rounded))
        #expect(!moves(to: target, from: target))
        #expect(moves(to: target, from: rounded))
        #expect(moves(to: target, from: rounded))
        #expect(!moves(to: target, from: rounded))
    }

    @Test mutating func hasPendingAttemptTracksMoveSettleRefusalAndForget() {
        #expect(!placement.hasPendingAttempt)
        #expect(moves(to: target, from: rounded))
        #expect(placement.hasPendingAttempt)
        #expect(!moves(to: target, from: rounded, later: 0.01))
        #expect(placement.hasPendingAttempt)
        #expect(!moves(to: target, from: target, later: 0.6))
        #expect(!placement.hasPendingAttempt)

        #expect(moves(to: target, from: rounded, later: 0.6))
        #expect(placement.hasPendingAttempt)
        #expect(moves(to: target, from: rounded, later: 0.6))
        #expect(placement.hasPendingAttempt)
        #expect(!moves(to: target, from: rounded, later: 0.6))
        #expect(!placement.hasPendingAttempt)

        #expect(moves(to: target, from: rounded.offsetBy(dx: 100, dy: 0)))
        #expect(placement.hasPendingAttempt)
        placement.forget("a")
        #expect(!placement.hasPendingAttempt)
    }

    @Test func toleranceAllowsTwoPointsPerEdge() {
        #expect(Placement.matches(target, target.offsetBy(dx: 2, dy: -2)))
        let wider = CGRect(x: target.minX, y: target.minY, width: target.width + 2, height: 832)
        #expect(Placement.matches(target, wider))
        #expect(!Placement.matches(target, target.offsetBy(dx: 2.1, dy: 0)))
        let taller = CGRect(
            x: target.minX, y: target.minY, width: target.width, height: target.height + 2.1)
        #expect(!Placement.matches(target, taller))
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
        #expect(frame.width == 720 && frame.height == 417)
    }

    @Test func centeredHandlesZeroNegativeAndOddDimensions() {
        let oddArea = CGRect(x: 10, y: 20, width: 101, height: 103)
        let oddDisplay = Display(
            id: 3, number: 3, frame: CGRect(x: 10, y: 0, width: 101, height: 123),
            tileArea: oddArea)
        for scale: CGFloat in [0, -0.5] {
            let frame = oddDisplay.centered(scale: scale)
            #expect(!frame.isNull)
            #expect(frame.size == .zero)
            #expect(frame.midX == oddArea.midX && frame.midY == oddArea.midY)
        }
        let tiny = oddDisplay.centered(scale: 0.001)
        #expect(!tiny.isNull)
        #expect(tiny.midX == oddArea.midX && tiny.midY == oddArea.midY)
    }

    @Test func centeredClampsLargeAndNonFiniteScalesToFullArea() {
        for scale: CGFloat in [1.5, .nan, .infinity, -.infinity] {
            #expect(left.centered(scale: scale) == area)
        }
    }

    @Test func screensWithEqualXStepTopToBottom() {
        let top = Display(
            id: 1, number: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), tileArea: area)
        let bottom = Display(
            id: 2, number: 2, frame: CGRect(x: 0, y: 900, width: 1440, height: 900),
            tileArea: CGRect(x: 0, y: 966, width: 1440, height: 834))
        #expect(Display.ordered([bottom, top]) == [top, bottom])
    }

    @Test func containingWithNoDisplaysIsNil() {
        #expect(Display.containing(area, in: []) == nil)
    }
}
