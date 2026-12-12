import CoreGraphics
import Testing

@testable import Rifo

// The bar's bottom edge here is 66 pt down, as on a screen with a 30 pt menu bar.
struct BarFitTests {
    private let barBottom: CGFloat = 66

    @Test func windowsStartingAtTheBarFit() {
        #expect(BarFit.check(barBottom: barBottom, windowTops: [66, 66]) == .fits)
    }

    @Test func aPointEitherWayStillFits() {
        #expect(BarFit.check(barBottom: barBottom, windowTops: [65]) == .fits)
        #expect(BarFit.check(barBottom: barBottom, windowTops: [67]) == .fits)
    }

    // A window AeroSpace sized for a larger screen, pushed up by macOS to fit this one.
    @Test func windowsUnderTheMenuBarCoverTheBar() {
        #expect(BarFit.check(barBottom: barBottom, windowTops: [30, 66]) == .covered(points: 36))
    }

    // The bar drawn 34 pt tall above a 36 pt gap.
    @Test func windowsBelowTheBarLeaveAGap() {
        #expect(BarFit.check(barBottom: 64, windowTops: [66]) == .gap(points: 2))
    }

    @Test func noWindowsMeansNothingToJudge() {
        #expect(BarFit.check(barBottom: barBottom, windowTops: []) == nil)
    }

    @Test func onlyMisfitsGiveAdvice() {
        #expect(BarFit.fits.advice(screenNumber: 1) == nil)
        #expect(BarFit.covered(points: 36).advice(screenNumber: 1)?.contains("restart") == true)
        #expect(BarFit.gap(points: 2).advice(screenNumber: 2)?.contains("gaps.outer.top") == true)
    }
}
